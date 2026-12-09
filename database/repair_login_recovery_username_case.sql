-- Admin login and recovery username casing repair.
-- Run after confirming lower(username) is unique in public.profiles.
-- This does not reset passwords or login limits.
begin;

CREATE UNIQUE INDEX IF NOT EXISTS profiles_username_lower_key
  ON public.profiles (lower(username));

CREATE OR REPLACE FUNCTION public.profile_login_v1 (
  p_username text,
  p_password text
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public', 'private', 'extensions', 'pg_temp'
  AS $function$
declare
  v_profile record;
  v_normalized_username text := lower(trim(coalesce(p_username, '')));
  v_subject_key_hash bytea;
  v_rate_limited boolean;
  v_retry_after_seconds integer;
  v_session_token text;
  v_expires_at timestamptz;
begin
  -- Use one rate-limit bucket for every casing of the same username.
  v_subject_key_hash := extensions.digest(
    convert_to('login:' || v_normalized_username, 'UTF8'),
    'sha256'
  );

  v_retry_after_seconds := private.auth_rate_limit_retry_after_seconds_v1(
    'login',
    v_subject_key_hash
  );
  if v_retry_after_seconds > 0 then
    return jsonb_build_object(
      'status', 'rate_limited',
      'rate_limited', true,
      'retry_after_seconds', v_retry_after_seconds
    );
  end if;

  select
    profile.id,
    profile.location_id,
    profile.name,
    profile.role,
    profile.email,
    profile.address,
    profile.phone,
    profile.must_change_password
  into v_profile
  from public.profiles profile
  where lower(profile.username) = v_normalized_username
    and profile.password = encode(extensions.digest(
      convert_to(coalesce(p_password, ''), 'UTF8'), 'sha256'), 'hex')
    and profile.location_id is not null
    and profile.is_active
  limit 1;

  if not found then
    v_rate_limited := private.record_auth_rate_limit_failure_v1(
      'login',
      v_subject_key_hash,
      5,
      interval '10 minutes',
      interval '5 minutes'
    );
    if v_rate_limited then
      v_retry_after_seconds := private.auth_rate_limit_retry_after_seconds_v1(
        'login',
        v_subject_key_hash
      );
      return jsonb_build_object(
        'status', 'rate_limited',
        'rate_limited', true,
        'retry_after_seconds', greatest(v_retry_after_seconds, 1)
      );
    end if;
    return null;
  end if;

  perform private.reset_auth_rate_limit_v1('login', v_subject_key_hash);

  select issued.session_token, issued.expires_at
    into v_session_token, v_expires_at
  from private.issue_app_session_v1(v_profile.id) issued;

  return jsonb_build_object(
    'session_token', v_session_token,
    'expires_at', v_expires_at,
    'profile', jsonb_build_object(
      'id', v_profile.id,
      'location_id', v_profile.location_id,
      'name', v_profile.name,
      'role', v_profile.role,
      'email', v_profile.email,
      'address', v_profile.address,
      'phone', v_profile.phone,
      'must_change_password', v_profile.must_change_password
    )
  );
end;
$function$;

GRANT EXECUTE ON FUNCTION "public"."profile_login_v1"(text, text) TO "anon";

GRANT EXECUTE ON FUNCTION "public"."profile_login_v1"(text, text) TO "service_role";

REVOKE ALL ON FUNCTION "public"."profile_login_v1"(text, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."profile_login_v1"(text, text) TO "postgres";

REVOKE ALL ON FUNCTION "public"."profile_login_v1"(text, text) FROM PUBLIC, "authenticated";

CREATE OR REPLACE FUNCTION public.password_recovery_begin_v1(p_username text, p_channel text)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'private', 'extensions', 'pg_temp'
AS $function$
declare
  v_profile public.profiles%rowtype;
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_destination text;
  v_id uuid := extensions.gen_random_uuid();
  v_bytes bytea := extensions.gen_random_bytes(4);
  v_code text;
begin
  if v_channel not in ('sms', 'email') then return null; end if;
  perform pg_advisory_xact_lock(hashtextextended('recovery:' || lower(trim(coalesce(p_username, ''))), 0));
  select * into v_profile from public.profiles
  where lower(username) = lower(trim(coalesce(p_username, ''))) and role = 'admin' and is_active;
  if not found then return null; end if;
  v_destination := case when v_channel = 'email' then v_profile.email else v_profile.phone end;
  if nullif(trim(coalesce(v_destination, '')), '') is null then return null; end if;
  if exists (
    select 1 from private.password_recovery_challenges
    where profile_id = v_profile.id and created_at > now() - interval '60 seconds'
  ) or (
    select count(*) from private.password_recovery_challenges
    where profile_id = v_profile.id and created_at > now() - interval '1 hour'
  ) >= 5 then return null; end if;

  v_code := lpad((mod(
    (get_byte(v_bytes, 0)::bigint << 24) +
    (get_byte(v_bytes, 1)::bigint << 16) +
    (get_byte(v_bytes, 2)::bigint << 8) +
    get_byte(v_bytes, 3)::bigint, 1000000
  ))::text, 6, '0');
  insert into private.password_recovery_challenges
    (id, profile_id, channel, code_hash, expires_at)
  values
    (v_id, v_profile.id, v_channel,
     extensions.digest(convert_to(v_id::text || ':' || v_code, 'UTF8'), 'sha256'),
     now() + interval '10 minutes');
  return jsonb_build_object('challenge_id', v_id, 'code', v_code, 'destination', v_destination);
end;
$function$;

create or replace function public.password_recovery_questions_begin_v1(p_username text)
returns jsonb
language plpgsql security definer
set search_path to 'public', 'private', 'extensions', 'pg_temp'
as $function$
declare
  v_profile public.profiles%rowtype;
  v_ids text[];
  v_id uuid;
begin
  if length(btrim(coalesce(p_username, ''))) > 128 then return null; end if;
  perform pg_advisory_xact_lock(hashtextextended('questions:' || lower(btrim(coalesce(p_username, ''))), 0));
  select * into v_profile from public.profiles
  where lower(username) = lower(btrim(coalesce(p_username, ''))) and role = 'admin' and is_active;
  if not found then return null; end if;
  if (select count(*) from private.password_recovery_questions where profile_id = v_profile.id) <> 3 then
    return null;
  end if;
  if exists (
    select 1 from private.password_recovery_question_challenges
    where profile_id = v_profile.id and created_at > now() - interval '60 seconds'
  ) or (
    select count(*) from private.password_recovery_question_challenges
    where profile_id = v_profile.id and created_at > now() - interval '1 hour'
  ) >= 5 then return null; end if;
  select array_agg(question_id) into v_ids from (
    select question_id from private.password_recovery_questions
    where profile_id = v_profile.id order by random()
  ) chosen;
  v_id := extensions.gen_random_uuid();
  insert into private.password_recovery_question_challenges
    (id, profile_id, first_question_id, second_question_id, third_question_id, expires_at)
  values (v_id, v_profile.id, v_ids[1], v_ids[2], v_ids[3], now() + interval '10 minutes');
  return jsonb_build_object(
    'challenge_id', v_id,
    'question_ids', jsonb_build_array(v_ids[1], v_ids[2], v_ids[3])
  );
end;
$function$;

commit;
notify pgrst, 'reload schema';
