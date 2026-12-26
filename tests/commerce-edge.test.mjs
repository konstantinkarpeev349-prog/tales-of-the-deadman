import {test} from 'node:test';
import assert from 'node:assert/strict';
const orderId='aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const requestId='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const userId='cccccccc-cccc-4ccc-cccc-cccccccccccc';
const vars={SUPABASE_URL:'http://isolated.invalid',SUPABASE_SERVICE_ROLE_KEY:'synthetic-service',SUPABASE_ANON_KEY:'synthetic-anon',COMMERCE_MODE:'test',COMMERCE_TEST_ORIGIN:'http://localhost:9000'};
let handler;
globalThis.Deno={env:{get:k=>vars[k]},serve:fn=>handler=fn};
let order, banned=false, owner=false, denied=false;
const response=value=>Response.json(value);
globalThis.fetch=async (target,init)=>{
 const path=new URL(target).pathname;
 if(path==='/auth/v1/user')return init.headers.Authorization==='Bearer synthetic-user'?response({id:userId}):new Response(null,{status:401});
 if(path.endsWith('/commerce_throttle'))return response(!denied);
 if(path.endsWith('/commerce_expire_simulator'))return response(0);
 if(path.endsWith('/commerce_create_mode')){const b=JSON.parse(init.body);order={id:orderId,request_id:b.p_request,user_id:b.p_user,amount:b.p_amount,payment_mode:b.p_mode,payment_status:'pending',expires_at:'2099-01-01'};return response(order)}
 if(path.endsWith('/account_access'))return response([{is_banned:banned,is_author:owner}]);
 if(path.endsWith('/commerce_orders'))return response(order?[order]:[]);
 if(path.endsWith('/commerce_payment')){const b=JSON.parse(init.body);order={...order,payment_status:b.p_status,provider_id:b.p_provider};return response(order)}
 throw Error('Unexpected mocked route '+path)
};
await import('../supabase/functions/commerce/index.ts');
const invoke=(body,token='synthetic-anon',origin=vars.COMMERCE_TEST_ORIGIN)=>handler(new Request('http://isolated.invalid/commerce',{method:'POST',headers:{origin,authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify({requestId,...body})}));
test('edge simulator: guest creation, status, cancellation, rejected users and refund',async()=>{
 assert.equal((await invoke({action:'create',amount:10000,quantity:1})).status,200);
 assert.equal((await invoke({action:'complete',orderId},'synthetic-user')).status,404);
 assert.equal((await invoke({action:'cancel',orderId})).status,200);
 assert.equal(order.payment_status,'canceled');
 assert.equal((await invoke({action:'create',amount:10000,quantity:1},'bad-token')).status,401);
 assert.equal((await invoke({action:'create',amount:10000,quantity:1},'synthetic-anon','http://wrong.invalid')).status,403);
 denied=true;assert.equal((await invoke({action:'status',orderId})).status,429);denied=false;
 await invoke({action:'create',amount:10000,quantity:1},'synthetic-user');
 banned=true;assert.equal((await invoke({action:'complete',orderId},'synthetic-user')).status,403);banned=false;
 await invoke({action:'complete',orderId},'synthetic-user');
 assert.equal(order.payment_status,'succeeded');
 assert.equal((await invoke({action:'refund',orderId,confirm:true},'synthetic-user')).status,400);
 owner=true;assert.equal((await invoke({action:'refund',orderId,confirm:true},'synthetic-user')).status,200);
 assert.equal(order.payment_status,'refunded');
 vars.COMMERCE_MODE='disabled';assert.equal((await invoke({action:'status',orderId})).status,503);
});
