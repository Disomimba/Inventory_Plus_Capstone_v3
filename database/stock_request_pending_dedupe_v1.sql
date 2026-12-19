-- Block duplicate stock requests: at most one pending restock and one pending
-- write-off per item per location (supersedes write_off_pending_dedupe_v1,
-- which covered write-offs only). A duplicate gets
-- 'stock_request_already_pending' with the first requester's details.
-- Undo: stock_request_pending_dedupe_v1_undo.sql

CREATE UNIQUE INDEX IF NOT EXISTS approval_requests_stock_pending_unique
  ON public.approval_requests USING btree (location_id, product_id, request_type)
  WHERE ((request_type = ANY (ARRAY['restock'::text, 'write_off'::text]))
    AND (status = 'pending'::text));
DROP INDEX IF EXISTS public.approval_requests_write_off_pending_unique;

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

CREATE OR REPLACE FUNCTION public.create_inventory_approval_request_v2 (
  p_session_token      text,
  p_operation_id       text,
  p_request_type       text,
  p_product_id         uuid,
  p_quantity           numeric,
  p_reason             text,
  p_note               text,
  p_proof_storage_path text,
  p_proof_file_name    text,
  p_proof_mime_type    text
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public', 'private', 'extensions', 'pg_temp'
  AS $function$
declare
  v_profile record;
  v_product record;
  v_upload private.approval_evidence_uploads;
  v_request public.approval_requests;
  v_existing public.approval_requests;
  v_operation_id text := nullif(trim(coalesce(p_operation_id, '')), '');
  v_type text := lower(trim(coalesce(p_request_type, '')));
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
  v_note text := nullif(trim(coalesce(p_note, '')), '');
  v_proof_path text := nullif(trim(coalesce(p_proof_storage_path, '')), '');
  v_proof_name text := nullif(trim(coalesce(p_proof_file_name, '')), '');
  v_proof_mime text := lower(nullif(trim(coalesce(p_proof_mime_type, '')), ''));
begin
  select * into v_profile
  from private.require_app_session_v1(p_session_token);
  if not found then raise exception 'Approval session is invalid or expired'; end if;
  if v_profile.role not in ('helper', 'bodegero', 'staff', 'cashier') then
    raise exception 'Only Cashier, Helper, or Bodegero accounts may request stock changes';
  end if;
  if v_operation_id is null or length(v_operation_id) < 16 then
    raise exception 'approval_submission_invalid';
  end if;
  if v_type not in ('restock', 'write_off') then
    raise exception 'Unsupported approval request type';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    'inventory-approval:' || v_operation_id,
    0
  ));
  select request.* into v_request
  from public.approval_requests request
  where request.submission_operation_id = v_operation_id;
  if found then
    if v_request.location_id is distinct from v_profile.location_id
        or v_request.requested_by_id is distinct from v_profile.profile_id
        or v_request.request_type is distinct from v_type
        or v_request.product_id is distinct from p_product_id then
      raise exception 'approval_submission_conflict';
    end if;
    return private.approval_request_json_v1(v_request);
  end if;

  if p_quantity is null or p_quantity <= 0 then
    raise exception 'Quantity must be greater than 0';
  end if;
  if v_proof_path is null then
    raise exception 'A supporting photo is required for stock requests';
  end if;
  if v_proof_path is not null or v_proof_name is not null or v_proof_mime is not null then
    if v_proof_path is null or v_proof_name is null or v_proof_mime is null then
      raise exception 'Photo evidence details are incomplete';
    end if;
    select upload.* into v_upload
    from private.approval_evidence_uploads upload
    where upload.storage_path = v_proof_path
      and upload.location_id = v_profile.location_id
      and upload.requested_by_id = v_profile.profile_id
      and upload.file_name = v_proof_name
      and upload.mime_type = v_proof_mime
      and upload.expires_at > now()
      and upload.cleanup_claimed_at is null
    for update;
    if not found then raise exception 'Valid uploaded photo evidence is required'; end if;
    if not exists (
      select 1 from storage.objects evidence
      where evidence.bucket_id = 'approval_evidence'
        and evidence.name = v_upload.storage_path
    ) then
      raise exception 'Uploaded proof image was not found';
    end if;
  end if;

  select product.id, product.location_id, product.product_name, product.sku,
      coalesce(product.unit, 'pcs') as unit,
      product.product_quantity, coalesce(product.is_active, true) as is_active
    into v_product
  from public.products product
  where product.id = p_product_id
    and product.location_id = v_profile.location_id;
  if not found or not v_product.is_active then
    raise exception 'Item not found, disabled, or outside the active location';
  end if;
  if v_type = 'write_off' and v_reason is null then
    raise exception 'A write-off reason is required';
  end if;
  if v_type = 'write_off' and p_quantity > v_product.product_quantity then
    raise exception 'Cannot request more than the current stock';
  end if;
  -- One pending request of each kind (restock / write-off) per item: when a
  -- second staff member asks for the same thing, tell them who already did
  -- instead of creating a duplicate.
  perform pg_advisory_xact_lock(hashtextextended(
    'inventory-stock-request-pending:' || v_profile.location_id::text
      || ':' || v_product.id::text || ':' || v_type,
    0
  ));
  select request.* into v_existing
  from public.approval_requests request
  where request.location_id = v_profile.location_id
    and request.product_id = v_product.id
    and request.request_type = v_type
    and request.status = 'pending'
  order by request.requested_at
  limit 1;
  if found then
    raise exception using
      message = 'stock_request_already_pending',
      detail = private.pending_stock_request_json_v1(v_existing)::text;
  end if;

  insert into public.approval_requests (
    location_id, request_type, requested_by_id, requested_by_name,
    requested_by_role, product_id, product_name, product_sku, unit,
    requested_quantity, stock_at_request, reason, note,
    proof_storage_path, proof_file_name, proof_mime_type,
    submission_operation_id
  ) values (
    v_profile.location_id, v_type, v_profile.profile_id,
    v_profile.profile_name, v_profile.role, v_product.id,
    v_product.product_name, coalesce(v_product.sku, ''), v_product.unit,
    p_quantity, v_product.product_quantity, v_reason, v_note,
    v_proof_path, v_proof_name, v_proof_mime,
    v_operation_id
  ) returning * into v_request;

  if v_proof_path is not null then
    delete from private.approval_evidence_uploads where id = v_upload.id;
  end if;
  perform private.upsert_inventory_approval_notification_v1(v_request);
  return private.approval_request_json_v1(v_request);
end;
$function$;

GRANT EXECUTE ON FUNCTION public.create_inventory_approval_request_v2(
  text, text, text, uuid, numeric, text, text, text, text, text
) TO anon, service_role, postgres;
REVOKE ALL ON FUNCTION public.create_inventory_approval_request_v2(
  text, text, text, uuid, numeric, text, text, text, text, text
) FROM PUBLIC, authenticated;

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

-- Replaced by the stock-request versions above.
DROP FUNCTION IF EXISTS public.pending_write_off_for_product_v1(text, uuid);
DROP FUNCTION IF EXISTS private.pending_write_off_json_v1(public.approval_requests);
