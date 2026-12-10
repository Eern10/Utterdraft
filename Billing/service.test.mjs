import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,createHmac,verify} from 'node:crypto';
import {Billing,digest,validMac,now,prices} from './service.mjs';
function fixture(){
 const {privateKey,publicKey}=generateKeyPairSync('ed25519');
 const sub={id:'sub_123',status:'created',quantity:1,paid_count:0}, invoice={subscription_id:sub.id,status:'paid',currency:'INR',amount_due:0,payment_id:'pay_123',billing_start:now()-10,billing_end:now()+86400};
 const pay={id:invoice.payment_id,currency:'INR',amount_refunded:0,status:'captured'};
 let creates=0;
 const api=async(method,path,body)=>{
   if(path.startsWith('/plans/')){const plan=path.slice(7);return {id:plan,period:'monthly',interval:1,item:{amount:prices[plan],currency:'INR'}};}
   if(path==='/subscriptions'){creates++;sub.plan_id=body.plan_id;invoice.amount_paid=pay.amount=prices[body.plan_id];assert.equal(body.total_count,12);return sub;}
   if(path==='/subscriptions/'+sub.id)return sub;
   if(path.endsWith('/cancel')){assert.equal(body.cancel_at_cycle_end,1);return sub;}
   if(path.startsWith('/invoices?'))return {items:[invoice]};
   if(path.startsWith('/payments/'))return pay;
   throw Error(path);
 };
 const billing=new Billing({file:':memory:',api,keyID:'test',keySecret:'sample',signingKey:privateKey,planIDs:{basic:'basic',classic:'classic',standard:'standard'},environment:'test'});
 const owner=digest('customer');
 async function status(){const s=await billing.status(owner);const bytes=Buffer.from(s.payload,'base64');assert(verify(null,bytes,publicKey,Buffer.from(s.signature,'base64')));return JSON.parse(bytes);}
 return {billing,owner,sub,invoice,pay,status,creates:()=>creates};
}
for(const plan of Object.keys(prices))test(plan+' monthly checkout and renewal',async()=>{
 const f=fixture(), b=f.billing;
 const [a,c]=await Promise.all([b.start(f.owner,plan),b.start(f.owner,plan)]);
 assert.equal(a.ticket,c.ticket);assert.equal(f.creates(),1);
 assert.equal((await f.status()).until,0);
 const signature=createHmac('sha256','sample').update('pay_123|sub_123').digest('hex');
 const callback={ticket:a.ticket,razorpay_subscription_id:f.sub.id,razorpay_payment_id:f.pay.id,razorpay_signature:signature};
 assert.equal((await b.confirm(callback)).paid,false);
 f.sub.status='active';f.sub.paid_count=1;
 assert.equal((await b.confirm(callback)).paid,true);
 assert.equal((await f.status()).plan,plan);
 await assert.rejects(b.start(f.owner,plan));
 f.invoice.billing_end+=86400;await b.webhook({payload:{subscription:{entity:f.sub}}});
 assert.equal((await f.status()).until,f.invoice.billing_end);
 await b.cancel(f.owner);assert.equal((await f.status()).stopping,true);
 f.pay.amount_refunded=f.pay.amount;assert.equal((await f.status()).until,0);
});
test('provider signatures and unpaid amounts',async()=>{
 const f=fixture(), s=await f.billing.start(f.owner,'standard');
 await assert.rejects(f.billing.confirm({ticket:s.ticket,razorpay_subscription_id:f.sub.id,razorpay_payment_id:f.pay.id,razorpay_signature:'invalid'}));
 f.sub.paid_count=1;f.invoice.amount_paid=99;assert.equal((await f.status()).until,0);
 assert.equal(validMac('body','invalid','key'),false);
});
