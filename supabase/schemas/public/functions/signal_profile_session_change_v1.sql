CREATE OR REPLACE FUNCTION public.signal_profile_session_change_v1()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
BEGIN
  INSERT INTO public.profile_session_realtime_signals (id, revision, changed_at)
  VALUES (true, 1, clock_timestamp())
  ON CONFLICT (id) DO UPDATE SET
    revision = public.profile_session_realtime_signals.revision + 1,
    changed_at = EXCLUDED.changed_at;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.signal_profile_session_change_v1()
  FROM PUBLIC, anon, authenticated;
