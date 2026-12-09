-- Wake signed-in clients when an administrator resets a password, changes a
-- role, or disables an account. The signal contains no staff identifiers.
begin;

create table if not exists public.profile_session_realtime_signals (
  id boolean primary key default true,
  revision bigint not null default 0,
  changed_at timestamptz not null default clock_timestamp(),
  constraint profile_session_realtime_signals_one_row check (id)
);

alter table public.profile_session_realtime_signals enable row level security;
revoke all on public.profile_session_realtime_signals
  from public, anon, authenticated;
grant select on public.profile_session_realtime_signals to anon;

drop policy if exists profile_session_realtime_signals_anon_read
  on public.profile_session_realtime_signals;
create policy profile_session_realtime_signals_anon_read
  on public.profile_session_realtime_signals
  for select to anon using (true);

create or replace function public.signal_profile_session_change_v1()
returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $function$
begin
  insert into public.profile_session_realtime_signals (id, revision, changed_at)
  values (true, 1, clock_timestamp())
  on conflict (id) do update set
    revision = public.profile_session_realtime_signals.revision + 1,
    changed_at = excluded.changed_at;
  return new;
end;
$function$;

revoke all on function public.signal_profile_session_change_v1()
  from public, anon, authenticated;

drop trigger if exists profiles_signal_session_change_v1 on public.profiles;
create trigger profiles_signal_session_change_v1
  after update of password, role, is_active on public.profiles
  for each row
  when (old.password is distinct from new.password
    or old.role is distinct from new.role
    or old.is_active is distinct from new.is_active)
  execute function public.signal_profile_session_change_v1();

do $publication$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'profile_session_realtime_signals'
  ) then
    alter publication supabase_realtime
      add table public.profile_session_realtime_signals;
  end if;
end;
$publication$;

commit;
