import {createHash, createHmac, randomBytes, timingSafeEqual, sign} from 'node:crypto';
import {DatabaseSync} from 'node:sqlite';

export const prices = Object.freeze({basic: 9900, classic: 19900, standard: 29900});
export const cycles = 12;
const terminal = new Set(['expired', 'cancelled', 'completed']);
export const digest = s => createHash('sha256').update(s).digest('hex');
export const now = () => Math.floor(Date.now()/1000);
export class BillingError extends Error {
  constructor(message, status = 400) { super(message); this.status = status; }
}
export function validMac(message, signature, secret) {
  if (typeof signature !== 'string' || !/^[a-f\d]{64}$/i.test(signature)) return false;
  return timingSafeEqual(createHmac('sha256', secret).update(message).digest(), Buffer.from(signature, 'hex'));
}
export function customer(header) {
  if (!/^Bearer [a-f0-9]{64}$/.test(header || '')) throw new BillingError('Subscription recovery key required.', 401);
  return digest(header.slice(7));
}

export class Billing {
  constructor({file, api, keyID, keySecret, signingKey, planIDs, environment}) {
    Object.assign(this, {api,keyID,keySecret,signingKey,planIDs,environment});
    this.db = new DatabaseSync(file);
    this.db.exec(`PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS sales (
        owner TEXT PRIMARY KEY, attempt TEXT UNIQUE NOT NULL, plan TEXT NOT NULL,
        sub TEXT UNIQUE, ticket TEXT UNIQUE, ticket_until INTEGER DEFAULT 0,
        state TEXT NOT NULL DEFAULT 'creating', paid_until INTEGER DEFAULT 0, stopping INTEGER DEFAULT 0
      );`);
    this.jobs = new Map();
  }
  row(owner) { return this.db.prepare('SELECT * FROM sales WHERE owner=?').get(owner); }
  async locked(owner, operation) {
    const previous = this.jobs.get(owner) || Promise.resolve();
    const job = previous.catch(()=>{}).then(operation);
    this.jobs.set(owner,job);
    try { return await job; } finally { if (this.jobs.get(owner) === job) this.jobs.delete(owner); }
  }
  async reconcile(row) {
    if (!row?.sub) return row;
    const sub = await this.api('GET','/subscriptions/'+row.sub);
    if (sub.id !== row.sub || sub.plan_id !== this.planIDs[row.plan] || sub.quantity !== 1)
      throw new BillingError('Subscription details need merchant review.', 409);
    let until = 0;
    if (sub.paid_count > 0) {
      const invoices = await this.api('GET','/invoices?subscription_id='+row.sub+'&count=100');
      for (const invoice of invoices.items) {
        if (invoice.subscription_id !== sub.id || invoice.status !== 'paid' || invoice.currency !== 'INR' ||
            invoice.amount_paid !== prices[row.plan] || invoice.amount_due !== 0 ||
            !(invoice.billing_start <= now() && invoice.billing_end > now()) || !invoice.payment_id) continue;
        const payment = await this.api('GET','/payments/'+encodeURIComponent(invoice.payment_id));
        if (payment.status === 'captured' && payment.id === invoice.payment_id && payment.currency === 'INR' &&
            payment.amount === prices[row.plan] && payment.amount_refunded === 0)
          until = Math.max(until,invoice.billing_end);
      }
    }
    this.db.prepare('UPDATE sales SET state=?, paid_until=? WHERE owner=? AND sub=?')
      .run(sub.status,until,row.owner,row.sub);
    return this.row(row.owner);
  }
  async start(owner,plan) {
    if (!Object.hasOwn(prices,plan)) throw new BillingError('Choose a valid plan.');
    return this.locked(owner,async()=>{
      let row = await this.reconcile(this.row(owner));
      if (row && !row.sub) throw new BillingError('Subscription creation is awaiting reconciliation. Contact the merchant before retrying.',409);
      if (row && (row.paid_until > now() || !terminal.has(row.state) && (row.plan !== plan || row.state !== 'created')))
        throw new BillingError('Manage your existing subscription before starting another.',409);
      if (!row || terminal.has(row.state)) {
        const planID = this.planIDs[plan];
        const remote = await this.api('GET','/plans/'+planID);
        if (remote.id !== planID || remote.period !== 'monthly' || remote.interval !== 1 ||
            remote.item.amount !== prices[plan] || remote.item.currency !== 'INR')
          throw new BillingError('Merchant plan configuration does not match the displayed price.',503);
        const attempt = randomBytes(16).toString('hex');
        this.db.prepare('INSERT OR REPLACE INTO sales(owner,attempt,plan) VALUES(?,?,?)').run(owner,attempt,plan);
        let sub;
        try {
          sub = await this.api('POST','/subscriptions',{plan_id:planID,quantity:1,total_count:cycles,customer_notify:1,
                                                       expire_by:now()+86400,notes:{skilltype_attempt:attempt}});
        } catch (error) {
          if (error.definitiveRejection) this.db.prepare('DELETE FROM sales WHERE attempt=? AND sub IS NULL').run(attempt);
          throw error;
        }
        if (!/^sub_[A-Za-z0-9]+$/.test(sub.id)) throw new BillingError('Unexpected provider response.',502);
        this.db.prepare('UPDATE sales SET sub=?,state=? WHERE attempt=?').run(sub.id,sub.status,attempt);
      }
      row = this.row(owner);
      const expiry = row.ticket_until > now() ? row.ticket_until : now()+900;
      const ticket = createHmac('sha256',this.keySecret).update(row.attempt+':'+expiry).digest('hex');
      this.db.prepare('UPDATE sales SET ticket=?,ticket_until=? WHERE owner=?').run(digest(ticket),expiry,owner);
      return {ticket};
    });
  }
  session(ticket) {
    if (typeof ticket !== 'string' || !/^[0-9a-f]{64}$/.test(ticket)) throw new BillingError('Invalid checkout session.',403);
    const row = this.db.prepare('SELECT * FROM sales WHERE ticket=? AND ticket_until>?').get(digest(ticket),now());
    if (!row) throw new BillingError('Checkout expired. Reopen it in SkillType.',403);
    return row;
  }
  async confirm(body) {
    const row = this.session(body.ticket);
    if (body.razorpay_subscription_id !== row.sub || !/^pay_[A-Za-z0-9]+$/.test(body.razorpay_payment_id) ||
        !validMac(body.razorpay_payment_id+'|'+row.sub,body.razorpay_signature,this.keySecret))
      throw new BillingError('Payment confirmation could not be verified.',403);
    return this.locked(row.owner,async()=> {
      const current = this.session(body.ticket);
      const updated = await this.reconcile(current);
      return {paid:updated.paid_until > now()};
    });
  }
  async status(owner) {
    return this.locked(owner,async()=>{
      const row = await this.reconcile(this.row(owner));
      const payload = {owner,mode:this.environment,plan:row?.plan || null,state:row?.state || 'none',
                       until:row?.paid_until || 0,stopping:!!row?.stopping,issued:now()};
      const data = Buffer.from(JSON.stringify(payload));
      return {payload:data.toString('base64'),signature:sign(null,data,this.signingKey).toString('base64')};
    });
  }
  async cancel(owner) {
    return this.locked(owner,async()=>{
      const row = await this.reconcile(this.row(owner));
      if (!row?.sub) throw new BillingError('No subscription is available to cancel.');
      if (row.stopping || terminal.has(row.state)) return {};
      const later = row.state === 'active' && row.paid_until > now();
      const sub = await this.api('POST','/subscriptions/'+row.sub+'/cancel',{cancel_at_cycle_end:later?1:0});
      this.db.prepare('UPDATE sales SET state=?,stopping=1 WHERE owner=?').run(sub.status,owner);
      return {};
    });
  }
  async webhook(event) {
    const sub = event.payload?.subscription?.entity;
    if (!sub?.id) return;
    let row = this.db.prepare('SELECT * FROM sales WHERE sub=?').get(sub.id);
    if (!row && sub.notes?.skilltype_attempt) {
      row = this.db.prepare('SELECT * FROM sales WHERE attempt=? AND sub IS NULL').get(sub.notes.skilltype_attempt);
    }
    if (!row) return;
    await this.locked(row.owner,async()=>{
      if (!row.sub && sub.plan_id === this.planIDs[row.plan])
        this.db.prepare('UPDATE sales SET sub=? WHERE attempt=? AND sub IS NULL').run(sub.id,row.attempt);
      await this.reconcile(this.row(row.owner));
    });
  }
}
