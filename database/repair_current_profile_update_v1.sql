-- Profile edits use the app's opaque session token, not a Supabase Auth JWT.
-- A direct anon UPDATE can affect zero rows under profiles RLS without error.
begin;

create or replace function public.current_profile_update_v1(
  p_session_token text,
  p_name text,
  p_email text,
  p_address text,
  p_phone text
) returns jsonb
language plpgsql
volatile
security definer
set search_path = public, private, extensions, pg_temp
as $$
declare
  v_session record;
  v_profile public.profiles%rowtype;
begin
  select * into v_session
  from private.require_app_session_v1(p_session_token);
  if not found then
    raise exception 'invalid_or_expired_session' using errcode = '28000';
  end if;
  if nullif(trim(coalesce(p_name, '')), '') is null then
    raise exception 'profile_name_required' using errcode = '22023';
  end if;
  if length(p_name) > 200
     or length(coalesce(p_email, '')) > 320
     or length(coalesce(p_phone, '')) > 50
     or length(coalesce(p_address, '')) > 1000 then
    raise exception 'invalid_profile_input' using errcode = '22023';
  end if;

  update public.profiles profile_row
  set name = trim(p_name),
      email = nullif(trim(coalesce(p_email, '')), ''),
      address = nullif(trim(coalesce(p_address, '')), ''),
      phone = nullif(trim(coalesce(p_phone, '')), '')
  where profile_row.id = v_session.profile_id
    and profile_row.location_id = v_session.location_id
  returning * into v_profile;

  if not found then
    raise exception 'current_profile_not_found' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'id', v_profile.id,
    'location_id', v_profile.location_id,
    'name', v_profile.name,
    'role', v_profile.role,
    'email', v_profile.email,
    'address', v_profile.address,
    'phone', v_profile.phone,
    'must_change_password', v_profile.must_change_password
  );
end;
$$;

revoke all on function public.current_profile_update_v1(text, text, text, text, text) from public, authenticated;
grant execute on function public.current_profile_update_v1(text, text, text, text, text) to anon, service_role;

commit;
