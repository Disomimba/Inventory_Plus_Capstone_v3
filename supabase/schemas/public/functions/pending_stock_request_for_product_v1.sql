-- Returns the pending restock / write-off (p_request_type) already filed for
-- an item at the caller's location, or null when it can be requested.
CREATE OR REPLACE FUNCTION public.pending_stock_request_for_product_v1 (
  p_session_token text,
  p_product_id    uuid,
  p_request_type  text
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public', 'private', 'extensions', 'pg_temp'
  AS $function$
declare
  v_profile record;
  v_existing public.approval_requests;
begin
  select * into v_profile
  from private.require_app_session_v1(p_session_token);
  if not found then raise exception 'Approval session is invalid or expired'; end if;

  select request.* into v_existing
  from public.approval_requests request
  where request.location_id = v_profile.location_id
    and request.product_id = p_product_id
    and request.request_type = lower(trim(coalesce(p_request_type, '')))
    and request.status = 'pending'
  order by request.requested_at
  limit 1;
  if not found then return null; end if;
  return private.pending_stock_request_json_v1(v_existing);
end;
$function$;

GRANT EXECUTE ON FUNCTION public.pending_stock_request_for_product_v1(text, uuid, text)
  TO anon, service_role, postgres;
REVOKE ALL ON FUNCTION public.pending_stock_request_for_product_v1(text, uuid, text)
  FROM PUBLIC, authenticated;
