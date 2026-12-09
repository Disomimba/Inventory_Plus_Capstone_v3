-- Apply after repair_login_recovery_username_case.sql.
-- Keep the existing recovery limits while returning a reason for rejected requests.
begin;

create or replace function public.password_recovery_begin_v1(p_username text, p_channel text)
returns jsonb
language plpgsql security definer
set search_path to 'public', 'private', 'extensions', 'pg_temp'
as $function$
declare
  v_profile public.profiles%rowtype;
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_destination text;
  v_id uuid := extensions.gen_random_uuid();
  v_bytes bytea := extensions.gen_random_bytes(4);
  v_code text;
  v_hour_count bigint;
  v_oldest_attempt timestamptz;
  v_latest_attempt timestamptz;
begin
  if v_channel not in ('sms', 'email') then
    return jsonb_build_object('reason', 'invalid_channel');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('recovery:' || lower(trim(coalesce(p_username, ''))), 0));
  select * into v_profile from public.profiles
  where lower(username) = lower(trim(coalesce(p_username, ''))) and role = 'admin' and is_active;
  if not found then
    return jsonb_build_object('reason', 'not_eligible');
  end if;
  v_destination := case when v_channel = 'email' then v_profile.email else v_profile.phone end;
  if nullif(trim(coalesce(v_destination, '')), '') is null then
    return jsonb_build_object('reason', 'not_eligible');
  end if;

  select count(*), min(created_at), max(created_at)
  into v_hour_count, v_oldest_attempt, v_latest_attempt
  from private.password_recovery_challenges
  where profile_id = v_profile.id and created_at > now() - interval '1 hour';
  if v_hour_count >= 5 then
    return jsonb_build_object(
      'reason', 'hourly_limit',
      'retry_after_seconds', greatest(1, ceil(extract(epoch from
        (v_oldest_attempt + interval '1 hour' - now())))::integer)
    );
  end if;
  if v_latest_attempt > now() - interval '60 seconds' then
    return jsonb_build_object(
      'reason', 'cooldown',
      'retry_after_seconds', greatest(1, ceil(extract(epoch from
        (v_latest_attempt + interval '60 seconds' - now())))::integer)
    );
  end if;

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

revoke all on function public.password_recovery_begin_v1(text, text) from public, anon, authenticated;
grant execute on function public.password_recovery_begin_v1(text, text) to service_role;
commit;
notify pgrst, 'reload schema';
