'use strict';
const ticket = location.hash.slice(1);
history.replaceState(null,'','/checkout');
const byId = id => document.getElementById(id);
const pay = byId('pay'), statusLine = byId('status');
async function post(route, data) {
  const r = await fetch(route,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({ticket,...data})});
  const result = await r.json();
  if (!r.ok) throw Error(result.error || 'Checkout is unavailable.');
  return result;
}
async function prepare() {
  const s = await post('/session',{});
  const title = s.plan[0].toUpperCase()+s.plan.slice(1);
  byId('plan').textContent = title;
  byId('price').textContent = '₹'+s.rupees+' per month';
  byId('mode').textContent = s.mode==='test' ? 'RAZORPAY TEST MODE' : 'MONTHLY SUBSCRIPTION';
  byId('terms').textContent = 'Up to '+s.cycles+' monthly charges of ₹'+s.rupees+' per authorization. Cancel renewal from SkillType before the next charge.';
  await new Promise((resolve,reject)=>{
    const script=document.createElement('script');
    script.src='https://checkout.razorpay.com/v1/checkout.js';
    script.onload=resolve;script.onerror=()=>reject(Error('Could not load Razorpay. Reopen checkout when connected.'));
    document.head.appendChild(script);
  });
  pay.disabled=false; statusLine.textContent='Authorize recurring payment in the secure checkout.';
  pay.onclick=()=>{
    pay.disabled=true;
    const widget=new Razorpay({key:s.key,subscription_id:s.subscription_id,name:'SkillType',
      description:title+' · ₹'+s.rupees+' monthly',theme:{color:'#93412b'},
      modal:{ondismiss(){pay.disabled=false;statusLine.textContent='Checkout closed. Return to SkillType to check your subscription.';}},
      handler:async response=>{
        pay.disabled=true;
        try {
          const result=await post('/confirm',response);
          statusLine.textContent=result.paid?'Payment verified. Return to SkillType to refresh your plan.':'Authorization received. Return to SkillType and refresh after the charge settles.';
        } catch(e) { statusLine.textContent=e.message+' Check status in SkillType before trying again.'; }
      }
    });
    widget.on('payment.failed',()=>{statusLine.textContent='The payment attempt failed. Retry in Razorpay or close checkout.';});
    widget.open();
  };
}
prepare().catch(e=>{statusLine.textContent=e.message;});
