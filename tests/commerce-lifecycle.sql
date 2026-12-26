begin;
insert into auth.users(id) values ('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa');
insert into public.account_access values ('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',false,false);
insert into public.commerce_products(id,title,kind,price,stock,published,available) values ('dddddddd-dddd-4ddd-dddd-dddddddddddd','Synthetic','print',12000,2,true,true);
do $$ declare a public.commerce_orders; b public.commerce_orders; begin
 a:=public.commerce_create_mode('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa','dddddddd-dddd-4ddd-dddd-dddddddddddd',0,1,false,'eeeeeeee-eeee-4eee-eeee-eeeeeeeeeeee','simulator');
 b:=public.commerce_create_mode('aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa','dddddddd-dddd-4ddd-dddd-dddddddddddd',0,1,false,'ffffffff-ffff-4fff-ffff-ffffffffffff','yookassa-test');
 begin perform public.commerce_create_mode(a.user_id,a.product_id,0,1,false,a.request_id,'yookassa-test');raise exception 'Mode changed';exception when others then if sqlerrm<>'Mode mismatch' then raise;end if;end;
 update public.commerce_orders set expires_at=now()-interval '1 second' where id in(a.id,b.id);
 if public.commerce_expire_simulator()<>1 then raise exception 'Expiry count';end if;
 if public.commerce_expire_simulator()<>0 then raise exception 'Double release';end if;
 if (select stock from public.commerce_products where id=a.product_id)<>1 then raise exception 'Bad stock';end if;
 if (select payment_status from public.commerce_orders where id=b.id)<>'pending' then raise exception 'Unverified external payment canceled';end if;
 perform public.commerce_payment(b.id,'external-test',b.amount,'RUB','succeeded');
 perform public.commerce_payment(b.id,'external-test',b.amount,'RUB','refunded');
 if not exists(select 1 from public.commerce_orders where id=b.id and paid_at is not null and refunded_at is not null) then raise exception 'Missing timestamps';end if;
end $$;
rollback;
select 'lifecycle checks passed';
