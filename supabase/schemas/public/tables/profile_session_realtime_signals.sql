CREATE TABLE public.profile_session_realtime_signals (
  id boolean PRIMARY KEY DEFAULT true,
  revision bigint NOT NULL DEFAULT 0,
  changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT profile_session_realtime_signals_one_row CHECK (id)
);

ALTER TABLE public.profile_session_realtime_signals ENABLE ROW LEVEL SECURITY;

CREATE POLICY profile_session_realtime_signals_anon_read
  ON public.profile_session_realtime_signals
  FOR SELECT TO anon USING (true);

GRANT SELECT ON public.profile_session_realtime_signals TO anon;
GRANT SELECT, INSERT, UPDATE ON public.profile_session_realtime_signals
  TO service_role, postgres;

CREATE TRIGGER profiles_signal_session_change_v1
  AFTER UPDATE OF password, role, is_active ON public.profiles
  FOR EACH ROW
  WHEN (OLD.password IS DISTINCT FROM NEW.password
    OR OLD.role IS DISTINCT FROM NEW.role
    OR OLD.is_active IS DISTINCT FROM NEW.is_active)
  EXECUTE FUNCTION public.signal_profile_session_change_v1();
