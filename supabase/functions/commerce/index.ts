import { testProvider, verifyPayment } from './yookassa.ts';
// Test environment only. No production payment path is enabled.
const env = Deno.env;
const url = env.get('SUPABASE_URL')!;
const secret = env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const origin = env.get('COMMERCE_TEST_ORIGIN') || '';
const headers = {'Content-Type':'application/json','Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin'};
const providerMode=env.get('COMMERCE_PROVIDER')==='yookassa-test';
const provider=()=>testProvider(env.get('YOOKASSA_TEST_SHOP_ID')||'',env.get('YOOKASSA_TEST_SECRET')||'');
const answer = (value:unknown,status=200)=>new Response(JSON.stringify(value),{status,headers});
async function api(path:string,body?:unknown,token=secret){
 const r=await fetch(url+path,{method:body===undefined?'GET':'POST',headers:{apikey:secret,Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
 if(!r.ok)throw Error('Database request failed');return r.json();
}
const rpc=(name:string,body:unknown)=>api('/rest/v1/rpc/'+name,body);
const uuid=(value:unknown)=>typeof value==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
Deno.serve(async req=>{
 if(env.get('COMMERCE_MODE')!=='test'||!origin||url.includes('wfivgzoiepldxddewvqf'))return answer({error:'Test payments disabled'},503);
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
 if(req.method!=='POST')return answer({error:'Forbidden'},403);
 if(providerMode&&new URL(req.url).pathname.endsWith('/webhook')){
  try{
   const body=await req.json();if(!body.object?.id||typeof body.object.id!=='string')return answer({error:'Invalid notification'},400);
   const p=provider();
   if(body.event==='refund.succeeded'){
    const refund=await p.getRefund(body.object.id);
    if(refund.status!=='succeeded'||refund.test!==true)return answer({error:'Refund not verified'},400);
    const payment=await p.get(refund.payment_id);
    const list=await api('/rest/v1/commerce_orders?id=eq.'+encodeURIComponent(payment.metadata?.order_id||''));
    const o=list[0];if(!o||o.payment_mode!=='yookassa-test'||refund.amount.currency!=='RUB'||refund.amount.value!==(o.amount/100).toFixed(2))return answer({error:'Refund mismatch'},400);
    verifyPayment(payment,o);
    await rpc('commerce_payment',{p_order:o.id,p_provider:payment.id,p_amount:o.amount,p_currency:'RUB',p_status:'refunded'});
   }else if(['payment.succeeded','payment.canceled','payment.waiting_for_capture'].includes(body.event)){
    const payment=await p.get(body.object.id);
    if(!uuid(payment.metadata?.order_id))return answer({error:'Invalid payment'},400);
    const list=await api('/rest/v1/commerce_orders?id=eq.'+payment.metadata.order_id);const o=list[0];if(!o||o.payment_mode!=='yookassa-test')return answer({error:'Unknown order'},404);
    verifyPayment(payment,o);await rpc('commerce_payment',{p_order:o.id,p_provider:payment.id,p_amount:o.amount,p_currency:'RUB',p_status:payment.status});
   }
   return answer({ok:true});
  }catch{return answer({error:'Verification failed'},400)}
 }
 if(req.headers.get('origin')!==origin)return answer({error:'Forbidden'},403);
 try{
  const b=await req.json(); const token=req.headers.get('authorization')?.replace(/^Bearer /i,'');
  let user=null;
  if(token&&token!==env.get('SUPABASE_ANON_KEY')){try{user=await api('/auth/v1/user',undefined,token)}catch{return answer({error:'Authentication required'},401)}}
  const bucket=user?.id||'guest';
  if(!await rpc('commerce_throttle',{p_bucket:bucket}))return answer({error:'Too many requests'},429);
  if(!uuid(b.requestId))return answer({error:'Invalid request'},400);
  if(b.action==='create'){
   if(b.productId!=null&&!uuid(b.productId)||!Number.isInteger(b.quantity)||b.productId==null&&!Number.isInteger(b.amount))return answer({error:'Invalid input'},400);
   await rpc('commerce_expire_simulator',{});const order=await rpc('commerce_create_mode',{p_user:user?.id||null,p_product:b.productId||null,p_amount:b.amount||0,p_quantity:b.quantity,p_anonymous:b.anonymous===true,p_request:b.requestId,p_mode:providerMode?'yookassa-test':'simulator'});
   if(providerMode&&order.payment_status==='pending'){
    const p=provider();const payment=order.provider_id?verifyPayment(await p.get(order.provider_id),order):await p.create(order,origin+'/Commerce.html');
    await rpc('commerce_payment',{p_order:order.id,p_provider:payment.id,p_amount:order.amount,p_currency:'RUB',p_status:payment.status});
    return answer({id:order.id,amount:order.amount,requestId:b.requestId,status:payment.status,confirmationUrl:payment.confirmation?.confirmation_url,test:true});
   }
   return answer({id:order.id,amount:order.amount,requestId:b.requestId,status:order.payment_status,test:true});
  }
  if(user){const active=await api('/rest/v1/account_access?user_id=eq.'+user.id+'&select=is_banned,is_author');if(!active[0]||active[0].is_banned)return answer({error:'Access denied'},403);
   if(b.action==='refund'&&active[0].is_author===true&&b.confirm===true&&uuid(b.orderId)){
    const list=await api('/rest/v1/commerce_orders?id=eq.'+b.orderId);const order=list[0];if(!order||order.payment_status!=='succeeded'||!order.provider_id)return answer({error:'Not found'},404);
    if(providerMode&&order.payment_mode==='yookassa-test'){const p=provider();verifyPayment(await p.get(order.provider_id),order);const refund=await p.refund(order.provider_id,order.amount,order.id);return answer({id:order.id,status:refund.status,test:true});}
    if(!order.provider_id.startsWith('test-'))return answer({error:'Not found'},404);
    const result=await rpc('commerce_payment',{p_order:order.id,p_provider:order.provider_id,p_amount:order.amount,p_currency:'RUB',p_status:'refunded'});return answer({id:result.id,status:result.payment_status,test:true});
   }}
  if(!uuid(b.orderId))return answer({error:'Invalid order'},400);
  const rows=await api('/rest/v1/commerce_orders?id=eq.'+b.orderId+'&request_id=eq.'+b.requestId);const o=rows[0];
  if(!o||o.user_id!==(user?.id||null)||o.payment_mode!==(providerMode?'yookassa-test':'simulator'))return answer({error:'Not found'},404);
  if(b.action==='status'&&providerMode&&o.provider_id&&o.payment_status==='pending'){const payment=verifyPayment(await provider().get(o.provider_id),o);await rpc('commerce_payment',{p_order:o.id,p_provider:payment.id,p_amount:o.amount,p_currency:'RUB',p_status:payment.status});return answer({id:o.id,amount:o.amount,status:payment.status,test:true});}
  if(b.action==='status')return answer({id:o.id,amount:o.amount,status:o.payment_status,test:true});
  if(!providerMode&&(b.action==='complete'||b.action==='cancel')){ if(Date.parse(o.expires_at)<=Date.now()){await rpc('commerce_expire_simulator',{});return answer({error:'Reservation expired'},409)}
   const result=await rpc('commerce_payment',{p_order:o.id,p_provider:'test-'+o.id,p_amount:o.amount,p_currency:'RUB',p_status:b.action==='complete'?'succeeded':'canceled'});
   return answer({id:result.id,amount:result.amount,status:result.payment_status,test:true});
  }
  return answer({error:'Unsupported action'},400);
 }catch{return answer({error:'Request rejected'},400)}
});
