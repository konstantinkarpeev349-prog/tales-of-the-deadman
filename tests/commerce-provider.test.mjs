import {test} from 'node:test';
import assert from 'node:assert/strict';
import {verifyPayment,minor,testProvider} from '../supabase/functions/commerce/yookassa.ts';
test('exact kopeks and test-only provider validation',()=>{
 const order={id:'synthetic',amount:12000};
 const p={id:'payment',test:true,status:'succeeded',amount:{value:'120.00',currency:'RUB'},metadata:{order_id:'synthetic'}};
 assert.equal(minor('120.00'),12000);
 assert.equal(verifyPayment(p,order),p);
 for(const patch of [{test:false},{amount:{value:'0.01',currency:'RUB'}},{amount:{value:'120.00',currency:'USD'}},{metadata:{order_id:'other'}},{status:'fake'}])assert.throws(()=>verifyPayment({...p,...patch},order));
 assert.throws(()=>verifyPayment(p,{...order,provider_id:'other'}));
 assert.throws(()=>testProvider('id','live_secret'));
});
