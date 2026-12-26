begin;
create table public.commerce_products (
 id uuid primary key default gen_random_uuid(), title text not null check(length(title) between 1 and 200), description text not null default '', kind text not null check(kind in ('ebook','print','collectible','digital','preorder')), image text, gallery text[] not null default '{}', price integer check(price > 0), stock integer check(stock >= 0), release_date date, delivery text, published boolean not null default false, available boolean not null default false, check(not available or (price is not null and stock is not null))
);
create table public.commerce_orders (
 id uuid primary key default gen_random_uuid(), user_id uuid references auth.users(id) on delete set null, product_id uuid references public.commerce_products(id), kind text not null check(kind in ('support','sale','preorder')), title text not null, amount integer not null check(amount between 100 and 500000000), currency text not null default 'RUB' check(currency='RUB'), quantity integer not null default 1 check(quantity between 1 and 100), anonymous boolean not null default false, payment_status text not null default 'pending' check(payment_status in ('pending','succeeded','canceled','refunded')), fulfillment text not null default 'pending' check(fulfillment in ('pending','processing','fulfilled','canceled')), delivery text, provider_id text unique, request_id uuid not null unique, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.commerce_news (
 id uuid primary key default gen_random_uuid(), title text not null check(length(title) between 1 and 200), summary text not null, body text not null, image text, category text not null check(category in ('Литература','Новости Архива','Обновления сайта','TODM Games','Анонсы','Предзаказы')), status text not null default 'draft' check(status in ('draft','published','archived')), publish_at timestamptz not null default now(), pinned boolean not null default false
);
create table public.commerce_audit (id bigint generated always as identity primary key, actor uuid, action text not null, object_id uuid, before_state jsonb, after_state jsonb, created_at timestamptz not null default now());
create table public.commerce_rate (bucket text primary key, window_start timestamptz not null, hits integer not null);
create function public.commerce_author() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.account_access where user_id=auth.uid() and is_author and not is_banned) $$;
create function public.commerce_active() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.account_access where user_id=auth.uid() and not is_banned) $$;
revoke all on function public.commerce_author(),public.commerce_active() from public,anon,authenticated;
grant execute on function public.commerce_author(),public.commerce_active() to anon,authenticated,service_role;
alter table public.commerce_products enable row level security;
alter table public.commerce_orders enable row level security;
alter table public.commerce_news enable row level security;
alter table public.commerce_audit enable row level security;
alter table public.commerce_rate enable row level security;
revoke all on public.commerce_products,public.commerce_orders,public.commerce_news,public.commerce_audit,public.commerce_rate from public,anon,authenticated;
grant select on public.commerce_products,public.commerce_news to anon,authenticated;
grant select on public.commerce_orders,public.commerce_audit to authenticated;
grant insert,update on public.commerce_products,public.commerce_news to authenticated;
create policy commerce_products_read on public.commerce_products for select to anon,authenticated using(published or public.commerce_author());
create policy commerce_products_insert on public.commerce_products for insert to authenticated with check(public.commerce_author());
create policy commerce_products_update on public.commerce_products for update to authenticated using(public.commerce_author()) with check(public.commerce_author());
create policy commerce_news_read on public.commerce_news for select to anon,authenticated using((status='published' and publish_at<=now()) or public.commerce_author());
create policy commerce_news_insert on public.commerce_news for insert to authenticated with check(public.commerce_author());
create policy commerce_news_update on public.commerce_news for update to authenticated using(public.commerce_author()) with check(public.commerce_author());
create policy commerce_orders_read on public.commerce_orders for select to authenticated using(public.commerce_author() or (user_id=auth.uid() and public.commerce_active()));
create policy commerce_audit_read on public.commerce_audit for select to authenticated using(public.commerce_author());
create function public.commerce_audit_change() returns trigger language plpgsql security definer set search_path='' as $$ begin insert into public.commerce_audit(actor,action,object_id,before_state,after_state) values(auth.uid(),tg_table_name||':'||tg_op,new.id,case when tg_op='UPDATE' then to_jsonb(old) end,to_jsonb(new)); return new; end $$;
revoke all on function public.commerce_audit_change() from public,anon,authenticated;
create trigger commerce_products_audit after insert or update on public.commerce_products for each row execute function public.commerce_audit_change();
create trigger commerce_news_audit after insert or update on public.commerce_news for each row execute function public.commerce_audit_change();
create trigger commerce_orders_audit after insert or update on public.commerce_orders for each row execute function public.commerce_audit_change();
create function public.commerce_create(p_user uuid,p_product uuid,p_amount integer,p_quantity integer,p_anonymous boolean,p_request uuid) returns public.commerce_orders language plpgsql security definer set search_path='' as $$
declare item public.commerce_products; result public.commerce_orders; begin
 perform pg_advisory_xact_lock(hashtextextended(p_request::text,0));
 if p_user is not null and not exists(select 1 from public.account_access where user_id=p_user and not is_banned) then raise exception 'Access denied'; end if;
 select * into result from public.commerce_orders where request_id=p_request;
 if found then if result.user_id is distinct from p_user or result.product_id is distinct from p_product or result.quantity<>p_quantity or (p_product is null and result.amount<>p_amount) then raise exception 'Request mismatch'; end if; return result; end if;
 if p_product is null then
  if p_quantity<>1 or p_amount not between 100 and 500000000 then raise exception 'Invalid amount'; end if;
  insert into public.commerce_orders(user_id,kind,title,amount,anonymous,request_id) values(p_user,'support','Поддержка TODM',p_amount,p_anonymous,p_request) returning * into result;
 else
  if p_user is null or p_quantity not between 1 and 100 then raise exception 'Invalid order'; end if;
  select * into item from public.commerce_products where id=p_product and published and available for update;
  if not found or item.stock<p_quantity or item.price::bigint*p_quantity>500000000 then raise exception 'Unavailable'; end if;
  update public.commerce_products set stock=stock-p_quantity where id=p_product;
  insert into public.commerce_orders(user_id,product_id,kind,title,amount,quantity,delivery,request_id) values(p_user,item.id,case when item.kind='preorder' then 'preorder' else 'sale' end,item.title,item.price*p_quantity,p_quantity,item.delivery,p_request) returning * into result;
 end if; return result;
end $$;
create function public.commerce_payment(p_order uuid,p_provider text,p_amount integer,p_currency text,p_status text) returns public.commerce_orders language plpgsql security definer set search_path='' as $$
declare result public.commerce_orders; begin
 select * into result from public.commerce_orders where id=p_order for update;
 if not found or p_provider is null or p_amount<>result.amount or p_currency<>result.currency or (result.provider_id is not null and result.provider_id<>p_provider) then raise exception 'Payment mismatch'; end if;
 if result.payment_status=p_status and result.provider_id=p_provider then return result; end if;
 if not ((result.payment_status='pending' and p_status in ('pending','succeeded','canceled')) or (result.payment_status='succeeded' and p_status='refunded')) then raise exception 'Invalid transition'; end if;
 if p_status='canceled' and result.product_id is not null then update public.commerce_products set stock=stock+result.quantity where id=result.product_id; end if;
 update public.commerce_orders set provider_id=p_provider,payment_status=p_status,updated_at=now(),fulfillment=case when p_status in ('canceled','refunded') then 'canceled' else fulfillment end where id=p_order returning * into result; return result;
end $$;
create function public.commerce_fulfill(p_order uuid,p_status text) returns void language plpgsql security definer set search_path='' as $$ begin if not public.commerce_author() then raise exception 'Access denied'; end if; if p_status not in ('processing','fulfilled') then raise exception 'Invalid status'; end if; update public.commerce_orders set fulfillment=p_status,updated_at=now() where id=p_order and payment_status='succeeded' and kind<>'support' and fulfillment in ('pending','processing'); if not found then raise exception 'Unavailable'; end if; end $$;
create function public.commerce_throttle(p_bucket text) returns boolean language plpgsql security definer set search_path='' as $$ declare n integer; begin insert into public.commerce_rate values(p_bucket,now(),1) on conflict(bucket) do update set hits=case when commerce_rate.window_start<now()-interval '1 minute' then 1 else commerce_rate.hits+1 end,window_start=case when commerce_rate.window_start<now()-interval '1 minute' then now() else commerce_rate.window_start end returning hits into n; return n<=12; end $$;
revoke all on function public.commerce_create(uuid,uuid,integer,integer,boolean,uuid),public.commerce_payment(uuid,text,integer,text,text),public.commerce_throttle(text),public.commerce_fulfill(uuid,text) from public,anon,authenticated;
grant execute on function public.commerce_create(uuid,uuid,integer,integer,boolean,uuid),public.commerce_payment(uuid,text,integer,text,text),public.commerce_throttle(text) to service_role;
grant execute on function public.commerce_fulfill(uuid,text) to authenticated;
grant all on public.commerce_products,public.commerce_orders,public.commerce_news,public.commerce_audit,public.commerce_rate to service_role;
insert into public.commerce_products(title,description,kind,image,published) values('Том I — Легенда о короле докаинов','Печатное издание готовится. Цена, тираж и сроки уточняются.','print','images/tome_1_tob_back.jpg',true);

create function public.commerce_image_ok(value text) returns boolean language sql immutable set search_path='' as $$ select value is null or value='' or (value ~* '^images/[a-z0-9_./-]+\.(jpg|jpeg|png|webp)$' and position('..' in value)=0) $$;
create function public.commerce_gallery_ok(value text[]) returns boolean language sql immutable set search_path='' as $$ select cardinality(value)<=20 and not exists(select 1 from unnest(value) as path where not public.commerce_image_ok(path)) $$;
alter table public.commerce_products add check(public.commerce_image_ok(image) and public.commerce_gallery_ok(gallery));
alter table public.commerce_news add check(public.commerce_image_ok(image));
commit;
