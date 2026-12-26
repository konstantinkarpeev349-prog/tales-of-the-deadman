-- Only synthetic test database. Entire test transaction rolls back.
begin;
insert into auth.users(id) values ('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa'),('bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb'),('cccccccc-cccc-4ccc-cccc-cccccccccccc');
insert into public.account_access values ('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',false,false),('bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb',false,true),('cccccccc-cccc-4ccc-cccc-cccccccccccc',true,false);
insert into public.commerce_products(id,title,kind,price,stock,published,available) values ('dddddddd-dddd-4ddd-dddd-dddddddddddd','Synthetic','print',12000,1,true,true);
insert into public.commerce_news(title,summary,body,category,status,publish_at) values ('draft','','','Литература','draft',now()),('future','','','Литература','published',now()+interval '1 day'),('public','','','Литература','published',now());
set local role anon;
do $$ begin
 if (select count(*) from public.commerce_news)<>1 then raise exception 'News exposure'; end if;
 if has_table_privilege('anon','public.commerce_orders','select') then raise exception 'Guest can read orders';end if;
 if has_function_privilege('anon','public.commerce_payment(uuid,text,integer,text,text)','execute') then raise exception 'Guest can change payments';end if;
end $$;
reset role;
set local role service_role;
do $$ declare o public.commerce_orders; retry public.commerce_orders; begin
 o:=public.commerce_create('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa','dddddddd-dddd-4ddd-dddd-dddddddddddd',1,1,false,'eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee');
 if o.amount<>12000 then raise exception 'Price manipulation';end if;
 retry:=public.commerce_create('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa','dddddddd-dddd-4ddd-dddd-dddddddddddd',999,1,false,'eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee');
 if retry.id<>o.id then raise exception 'Idempotence'; end if;
 begin perform public.commerce_create('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa','dddddddd-dddd-4ddd-dddd-dddddddddddd',1,1,false,'11111111-1111-4111-8111-111111111111'); raise exception 'Oversold'; exception when others then if sqlerrm<>'Unavailable' then raise; end if; end;
 begin perform public.commerce_create('bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb',null,100,1,false,'11111111-1111-4111-8111-111111111111'); raise exception 'Banned allowed'; exception when others then if sqlerrm<>'Access denied' then raise; end if; end;
 begin perform public.commerce_payment(o.id,'test-1',1,'RUB','succeeded'); raise exception 'Amount mismatch accepted'; exception when others then if sqlerrm<>'Payment mismatch' then raise; end if; end;
 perform public.commerce_payment(o.id,'test-1',12000,'RUB','canceled'); perform public.commerce_payment(o.id,'test-1',12000,'RUB','canceled');
 if (select stock from public.commerce_products where id=o.product_id)<>1 then raise exception 'Stock release mismatch'; end if;
 o:=public.commerce_create('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',null,10000,1,true,'22222222-2222-4222-8222-222222222222');
 perform public.commerce_payment(o.id,'test-2',10000,'RUB','succeeded'); perform public.commerce_payment(o.id,'test-2',10000,'RUB','succeeded');perform public.commerce_payment(o.id,'test-2',10000,'RUB','refunded');
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',true);
do $$ begin if (select count(*) from public.commerce_orders)<>2 then raise exception 'Own order visibility';end if; if has_table_privilege('authenticated','public.commerce_orders','update') then raise exception 'Direct update';end if; if public.commerce_author() then raise exception 'Role escalation';end if; end $$;
select set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb',true);
do $$ begin if (select count(*) from public.commerce_orders)<>0 then raise exception 'Foreign order exposure';end if;end $$;
select set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-cccc-cccccccccccc',true);
do $$ begin if (select count(*) from public.commerce_orders)<>2 then raise exception 'Author visibility';end if; if (select count(*) from public.commerce_news)<>3 then raise exception 'Author news visibility';end if; end $$;
reset role;
rollback;
select 'commerce SQL checks passed';
