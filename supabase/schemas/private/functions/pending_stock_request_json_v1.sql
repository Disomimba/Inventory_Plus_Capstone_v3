-- Who already asked for a pending restock / write-off, for the
-- "already requested" message.
CREATE OR REPLACE FUNCTION private.pending_stock_request_json_v1 (
  p_request public.approval_requests
)
  RETURNS jsonb
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public', 'private', 'pg_temp'
  AS $function$
  select jsonb_build_object(
    'id', p_request.id,
    'request_type', p_request.request_type,
    'product_id', p_request.product_id,
    'product_name', p_request.product_name,
    'requested_by_name', p_request.requested_by_name,
    'requested_by_role', p_request.requested_by_role,
    'requested_at', p_request.requested_at,
    'quantity', p_request.requested_quantity,
    'unit', p_request.unit,
    'reason', p_request.reason
  )
$function$;

REVOKE ALL ON FUNCTION "private"."pending_stock_request_json_v1"(public.approval_requests) FROM PUBLIC;
