-- Apply after the inventory approval, evidence, discount, and notification migrations.
-- Existing approved restocks remain completed; only new orders use received_at.
alter table public.approval_requests
  add column if not exists ordered_quantity numeric,
  add column if not exists received_quantity numeric,
  add column if not exists received_at timestamptz,
  add column if not exists received_by_id bigint references public.profiles(id),
  add column if not exists received_by_name text,
  add column if not exists receipt_proof_path text,
  add column if not exists receipt_proof_file_name text,
  add column if not exists receipt_proof_mime_type text;

alter table public.approval_requests
  add constraint approval_restock_quantities_v1 check (
    (ordered_quantity is null or ordered_quantity > 0) and
    (received_quantity is null or received_quantity > 0) and
    (received_quantity is null or received_at is not null)
  );

create unique index if not exists approval_restock_open_order_unique_v1
  on public.approval_requests (location_id, product_id)
  where request_type = 'restock' and
    (status = 'pending' or (status = 'approved' and
      ordered_quantity is not null and received_at is null));

create or replace function public.pending_stock_request_for_product_v1(
  p_session_token text, p_product_id uuid, p_request_type text
) returns jsonb language plpgsql stable security definer
set search_path = public, private, extensions, pg_temp as $$
declare v_profile record; v_request public.approval_requests;
begin
  select * into v_profile from private.require_app_session_v1(p_session_token);
  if not found then raise exception 'Approval session is invalid or expired'; end if;
  select * into v_request from public.approval_requests request
    where request.location_id = v_profile.location_id
      and request.product_id = p_product_id
      and request.request_type = lower(trim(coalesce(p_request_type, '')))
      and (request.status = 'pending' or
        (request.request_type = 'restock' and request.status = 'approved'
         and request.ordered_quantity is not null and request.received_at is null))
    order by request.requested_at limit 1;
  if not found then return null; end if;
  return private.pending_stock_request_json_v1(v_request) ||
    jsonb_build_object('status', case when v_request.status = 'approved'
      then 'ordered' else 'pending' end);
end $$;

create or replace function public.guard_restock_order_transition_v1()
returns trigger language plpgsql as $$
begin
  if old.request_type = 'restock' and old.status = 'pending' and
      new.status = 'approved' and new.ordered_quantity is null then
    raise exception 'Restocks must be ordered before they can be received';
  end if;
  return new;
end $$;
drop trigger if exists guard_restock_order_transition_v1 on public.approval_requests;
create trigger guard_restock_order_transition_v1 before update on public.approval_requests
for each row execute function public.guard_restock_order_transition_v1();

create or replace function private.approval_request_json_v1(
  p_request public.approval_requests
) returns jsonb language sql stable security definer
set search_path = public, private, pg_temp as $$
  select jsonb_build_object(
    'id', p_request.id, 'location_id', p_request.location_id,
    'location_name', (select location.location_name from public.locations location
      where location.id = p_request.location_id),
    'request_type', p_request.request_type, 'status', p_request.status,
    'requested_by_id', p_request.requested_by_id,
    'requested_by_name', p_request.requested_by_name,
    'requested_by_role', p_request.requested_by_role,
    'requested_at', p_request.requested_at,
    'reviewed_by_id', p_request.reviewed_by_id,
    'reviewed_by_name', p_request.reviewed_by_name,
    'reviewed_at', p_request.reviewed_at,
    'product_id', p_request.product_id, 'product_name', p_request.product_name,
    'product_sku', p_request.product_sku, 'unit', p_request.unit,
    'requested_quantity', p_request.requested_quantity,
    'stock_at_request', p_request.stock_at_request,
    'current_stock', coalesce((select product.product_quantity from public.products product
      where product.id = p_request.product_id and product.location_id = p_request.location_id), p_request.stock_at_request),
    'reason', p_request.reason, 'note', p_request.note,
    'review_note', p_request.review_note, 'transaction_id', p_request.transaction_id,
    'proof_storage_path', p_request.proof_storage_path,
    'proof_file_name', p_request.proof_file_name,
    'proof_mime_type', p_request.proof_mime_type,
    'ordered_quantity', p_request.ordered_quantity,
    'received_quantity', p_request.received_quantity,
    'received_at', p_request.received_at,
    'received_by_name', p_request.received_by_name,
    'receipt_proof_path', p_request.receipt_proof_path,
    'receipt_proof_file_name', p_request.receipt_proof_file_name,
    'receipt_proof_mime_type', p_request.receipt_proof_mime_type,
    'discount_mode', p_request.discount_mode,
    'discount_value', p_request.discount_value,
    'discount_amount', p_request.discount_amount,
    'discount_effective_percentage', p_request.discount_effective_percentage,
    'subtotal_amount', p_request.subtotal_amount,
    'cart_items', p_request.cart_items,
    'cart_fingerprint', p_request.cart_fingerprint,
    'checkout_token', p_request.checkout_token,
    'used_at', p_request.used_at, 'used_order_id', p_request.used_order_id
  )
$$;

create or replace function public.order_restock_request_v1(
  p_session_token text, p_request_id uuid, p_ordered_quantity numeric,
  p_review_note text default null
) returns jsonb language plpgsql volatile security definer
set search_path = public, private, extensions, pg_temp as $$
declare v_profile record; v_request public.approval_requests;
begin
  select * into v_profile from private.require_app_session_v1(p_session_token);
  if not found or v_profile.role <> 'admin' then raise exception 'Admin session required'; end if;
  if p_ordered_quantity is null or p_ordered_quantity <= 0 or
      p_ordered_quantity::text in ('NaN', 'Infinity', '-Infinity') then
    raise exception 'Order quantity must be greater than zero'; end if;
  select * into v_request from public.approval_requests
    where id = p_request_id for update;
  if not found or v_request.location_id <> v_profile.location_id or
      v_request.request_type <> 'restock' or v_request.status <> 'pending' then
    raise exception 'Pending restock request not found in this store'; end if;
  update public.approval_requests set status = 'approved',
    ordered_quantity = p_ordered_quantity,
    reviewed_by_id = v_profile.profile_id, reviewed_by_name = v_profile.profile_name,
    reviewed_at = now(), review_note = nullif(trim(coalesce(p_review_note, '')), '')
    where id = p_request_id returning * into v_request;
  perform private.upsert_inventory_approval_notification_v1(v_request);
  update public.notifications set
    title = 'Restock order accepted',
    body = 'Your request for ' || v_request.requested_quantity || ' ' || v_request.unit ||
      ' of ' || v_request.product_name || ' was accepted. Admin ordered ' ||
      v_request.ordered_quantity || ' ' || v_request.unit || '. Awaiting delivery.',
    payload = payload || jsonb_build_object('stage', 'ordered',
      'orderedQuantity', v_request.ordered_quantity)
  where location_id = v_request.location_id::text and is_resolved = false
    and payload ->> 'category' = 'inventoryApproval'
    and payload ->> 'approvalRequestId' = v_request.id::text;
  return private.approval_request_json_v1(v_request);
end $$;

create or replace function public.restock_receipt_evidence_path_v1(
  p_session_token text, p_request_id uuid
) returns text language plpgsql stable security definer
set search_path = public, private, pg_temp as $$
declare v_profile record; v_request public.approval_requests;
begin
  select * into v_profile from private.require_app_session_v1(p_session_token);
  if not found or v_profile.role not in ('admin', 'helper', 'bodegero') then
    raise exception 'Admin or Helper session required'; end if;
  select * into v_request from public.approval_requests where id = p_request_id;
  if not found or v_request.location_id <> v_profile.location_id or
      v_request.request_type <> 'restock' or v_request.status <> 'approved' or
      v_request.ordered_quantity is null or v_request.received_at is not null then
    raise exception 'Restock order not found in this store'; end if;
  return 'receipts/' || v_request.id::text;
end $$;

create or replace function public.open_restock_orders_v1(p_session_token text)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp as $$
declare v_profile record; v_records jsonb;
begin
  select * into v_profile from private.require_app_session_v1(p_session_token);
  if not found or v_profile.role not in ('admin', 'helper', 'bodegero') then
    raise exception 'Admin or Helper session required'; end if;
  select coalesce(jsonb_agg(private.approval_request_json_v1(scoped.row_value)
      order by scoped.reviewed_at desc), '[]'::jsonb) into v_records
  from (select request as row_value, request.reviewed_at
    from public.approval_requests request
    where request.location_id = v_profile.location_id
      and request.request_type = 'restock' and request.status = 'approved'
      and request.ordered_quantity is not null and request.received_at is null
    order by request.reviewed_at desc limit 100) scoped;
  return v_records;
end $$;

create or replace function public.restock_receipt_proof_access_v1(
  p_session_token text, p_request_id uuid
) returns text language plpgsql stable security definer
set search_path = public, private, pg_temp as $$
declare v_profile record; v_request public.approval_requests;
begin
  select * into v_profile from private.require_app_session_v1(p_session_token);
  if not found then raise exception 'Session required'; end if;
  select * into v_request from public.approval_requests where id = p_request_id;
  if not found or v_request.location_id <> v_profile.location_id or
      (v_profile.role not in ('admin', 'helper', 'bodegero') and
       v_request.requested_by_id <> v_profile.profile_id) then
    raise exception 'Receipt proof unavailable'; end if;
  return v_request.receipt_proof_path;
end $$;

create or replace function public.receive_restock_request_v1(
  p_session_token text, p_request_id uuid, p_received_quantity numeric,
  p_proof_path text default null, p_proof_file_name text default null,
  p_proof_mime_type text default null
) returns jsonb language plpgsql volatile security definer
set search_path = public, private, extensions, pg_temp as $$
declare v_profile record; v_request public.approval_requests;
  v_product record; v_new_quantity numeric; v_transaction_id uuid;
begin
  select * into v_profile from private.require_app_session_v1(p_session_token);
  if not found or v_profile.role not in ('admin', 'helper', 'bodegero') then
    raise exception 'Admin or Helper session required'; end if;
  if p_received_quantity is null or p_received_quantity <= 0 or
      p_received_quantity::text in ('NaN', 'Infinity', '-Infinity') then
    raise exception 'Received quantity must be greater than zero'; end if;
  select * into v_request from public.approval_requests where id = p_request_id for update;
  if not found or v_request.location_id <> v_profile.location_id or
      v_request.request_type <> 'restock' or v_request.status <> 'approved' or
      v_request.ordered_quantity is null then
    raise exception 'Restock order not found in this store'; end if;
  if v_request.received_at is not null then raise exception 'Restock already received'; end if;
  if v_profile.role <> 'admin' and
      (p_proof_path is distinct from 'receipts/' || v_request.id::text or
       nullif(trim(coalesce(p_proof_file_name, '')), '') is null or
       p_proof_mime_type not in ('image/jpeg', 'image/png', 'image/webp', 'image/gif')) then
    raise exception 'Helper receipt requires image proof'; end if;
  if p_proof_path is not null and p_proof_path <> 'receipts/' || v_request.id::text then
    raise exception 'Receipt proof does not match this order'; end if;
  if p_proof_path is not null and not exists (
    select 1 from storage.objects where bucket_id = 'approval_evidence'
      and name = p_proof_path
  ) then raise exception 'Receipt proof upload is missing'; end if;
  select product_quantity, coalesce(is_active, true) as is_active into v_product
    from public.products where id = v_request.product_id
      and location_id = v_profile.location_id for update;
  if not found or not v_product.is_active then raise exception 'Item unavailable'; end if;
  v_new_quantity := v_product.product_quantity + p_received_quantity;
  update public.products set product_quantity = v_new_quantity
    where id = v_request.product_id and location_id = v_profile.location_id;
  insert into public.transaction_history (
    product_id, transaction_type, quantity_change, new_quantity,
    location_id, user_id, user_name, note
  ) values (
    v_request.product_id, 'stock_in', p_received_quantity, v_new_quantity,
    v_profile.location_id, v_profile.profile_id, v_profile.profile_name,
    'Restock order received (' || v_request.id::text || ')'
  ) returning id into v_transaction_id;
  update public.approval_requests set received_quantity = p_received_quantity,
    received_at = now(), received_by_id = v_profile.profile_id,
    received_by_name = v_profile.profile_name, transaction_id = v_transaction_id,
    receipt_proof_path = p_proof_path, receipt_proof_file_name = p_proof_file_name,
    receipt_proof_mime_type = p_proof_mime_type
    where id = p_request_id returning * into v_request;
  perform private.upsert_inventory_approval_notification_v1(v_request);
  update public.notifications set
    title = 'Restock received',
    body = v_request.received_quantity || ' ' || v_request.unit || ' of ' ||
      v_request.product_name || ' arrived and was added to stock.',
    payload = payload || jsonb_build_object('stage', 'received',
      'orderedQuantity', v_request.ordered_quantity,
      'receivedQuantity', v_request.received_quantity)
  where location_id = v_request.location_id::text and is_resolved = false
    and payload ->> 'category' = 'inventoryApproval'
    and payload ->> 'approvalRequestId' = v_request.id::text;
  return private.approval_request_json_v1(v_request);
end $$;

revoke all on function public.order_restock_request_v1(text, uuid, numeric, text) from public, authenticated;
grant execute on function public.order_restock_request_v1(text, uuid, numeric, text) to anon;
revoke all on function public.restock_receipt_evidence_path_v1(text, uuid) from public, authenticated;
grant execute on function public.restock_receipt_evidence_path_v1(text, uuid) to anon, service_role;
revoke all on function public.open_restock_orders_v1(text) from public, authenticated;
grant execute on function public.open_restock_orders_v1(text) to anon;
revoke all on function public.restock_receipt_proof_access_v1(text, uuid) from public, authenticated;
grant execute on function public.restock_receipt_proof_access_v1(text, uuid) to anon, service_role;
revoke all on function public.receive_restock_request_v1(text, uuid, numeric, text, text, text) from public, authenticated;
grant execute on function public.receive_restock_request_v1(text, uuid, numeric, text, text, text) to anon;
