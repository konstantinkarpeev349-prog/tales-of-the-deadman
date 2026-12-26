begin;
alter table public.commerce_orders add column expires_at timestamptz not null default (now()+interval '30 minutes');
alter table public.commerce_orders add column paid_at timestamptz, add column refunded_at timestamptz;
alter table public.commerce_orders add column payment_mode text not null default 'simulator' check(payment_mode in ('simulator','yookassa-test'));
create index commerce_orders_pending_expiration on public.commerce_orders(expires_at) where payment_status='pending';
create index commerce_orders_user on public.commerce_orders(user_id,created_at desc);
create index commerce_audit_object on public.commerce_audit(object_id,created_at desc);
create function public.commerce_expire_simulator() returns integer language plpgsql security definer set search_path='' as $$
declare item public.commerce_orders; n integer:=0;
begin
 for item in select * from public.commerce_orders where payment_status='pending' and expires_at<=now() and payment_mode='simulator' order by id for update skip locked loop
  perform public.commerce_payment(item.id,coalesce(item.provider_id,'test-'||item.id::text),item.amount,item.currency,'canceled');
  n:=n+1;
 end loop;
 return n;
end $$;
revoke all on function public.commerce_expire_simulator() from public,anon,authenticated;
grant execute on function public.commerce_expire_simulator() to service_role;
create function public.commerce_stamp_payment() returns trigger language plpgsql set search_path='' as $$
begin
 if new.payment_status is distinct from old.payment_status then
  if new.payment_status='succeeded' then new.paid_at:=now();
  elsif new.payment_status='refunded' then new.refunded_at:=now(); end if;
 end if;
 return new;
end $$;
revoke all on function public.commerce_stamp_payment() from public,anon,authenticated;
create trigger commerce_payment_timestamp before update on public.commerce_orders for each row execute function public.commerce_stamp_payment();
-- Bind payment mode atomically to reservation and reject a switch on retry.
create function public.commerce_create_mode(p_user uuid,p_product uuid,p_amount integer,p_quantity integer,p_anonymous boolean,p_request uuid,p_mode text) returns public.commerce_orders language plpgsql security definer set search_path='' as $$
declare result public.commerce_orders; existing boolean;
begin
 if p_mode not in ('simulator','yookassa-test') then raise exception 'Invalid mode';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_request::text,0));
 select exists(select 1 from public.commerce_orders where request_id=p_request) into existing;
 result:=public.commerce_create(p_user,p_product,p_amount,p_quantity,p_anonymous,p_request);
 if existing and result.payment_mode<>p_mode then raise exception 'Mode mismatch';end if;
 if not existing then update public.commerce_orders set payment_mode=p_mode where id=result.id returning * into result;end if;
 return result;
end $$;
revoke all on function public.commerce_create_mode(uuid,uuid,integer,integer,boolean,uuid,text) from public,anon,authenticated;
grant execute on function public.commerce_create_mode(uuid,uuid,integer,integer,boolean,uuid,text) to service_role;
-- Do not expose idempotency credentials (guest order recovery tokens) in public views.
-- Orders are visible only to their owner or the author; guest rows never match auth.uid().
commit;
