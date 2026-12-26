// Payment provider adapter reserved for a separately configured TEST shop.
// A provider response is authoritative only after retrieval over authenticated HTTPS.
export type Payment = {id:string;test:boolean;status:string;amount:{value:string;currency:string};metadata:{order_id:string};confirmation?:{confirmation_url:string}};
export const minor=(value:string)=>/^\d+\.\d{2}$/.test(value)?Number(value.replace('.','')):NaN;
export function verifyPayment(payment:Payment,order:{id:string;amount:number;provider_id?:string|null}){
 if(payment.test!==true||payment.metadata?.order_id!==order.id||payment.amount?.currency!=='RUB'||minor(payment.amount.value)!==order.amount||(order.provider_id&&payment.id!==order.provider_id)||!['pending','succeeded','canceled'].includes(payment.status))throw Error('Payment mismatch');
 return payment;
}
export function testProvider(shop:string,secret:string){
 if(!shop||!secret.startsWith('test_'))throw Error('Test credentials required');
 const call=async(path:string,payload?:unknown,key?:string)=>{const r=await fetch('https://api.yookassa.ru/v3/'+path,{method:payload?'POST':'GET',headers:{Authorization:'Basic '+btoa(shop+':'+secret),'Content-Type':'application/json',...(key?{'Idempotence-Key':key}:{})},body:payload?JSON.stringify(payload):undefined});if(!r.ok)throw Error('Provider request failed');return r.json()};
 return {create:async(order:{id:string;amount:number},returnUrl:string)=>verifyPayment(await call('payments',{amount:{value:(order.amount/100).toFixed(2),currency:'RUB'},capture:true,confirmation:{type:'redirect',return_url:returnUrl},description:'TODM test '+order.id,metadata:{order_id:order.id}},order.id),order),get:(id:string)=>call('payments/'+encodeURIComponent(id)),refund:(providerId:string,amount:number,key:string)=>call('refunds',{payment_id:providerId,amount:{value:(amount/100).toFixed(2),currency:'RUB'}},key),getRefund:(id:string)=>call('refunds/'+encodeURIComponent(id))};
}
