'use strict';
const crypto = require('node:crypto');

const PREFIX = '/api/integration/v1';

function safeEqual(a, b) {
  const x = Buffer.from(String(a || ''), 'utf8');
  const y = Buffer.from(String(b || ''), 'utf8');
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}
function auth(req, res, next) {
  const expected = process.env.N8N_INTEGRATION_API_KEY || '';
  if (expected.length < 32) return res.status(503).json({ error: 'Integration API is not configured' });
  if (!safeEqual(req.get('x-integration-key'), expected)) return res.status(401).json({ error: 'Unauthorized' });
  next();
}
function text(value, max) {
  if (value == null) return null;
  const v = String(value).trim();
  return v ? v.slice(0, max || 200) : null;
}
function mobile(value) { return String(value || '').replace(/\D/g, '').slice(-10); }
async function enqueue(pool, type, data) {
  const id = crypto.randomUUID();
  const payload = { event_id: id, event_type: type, occurred_at: new Date().toISOString(), data: data };
  await pool.query('INSERT INTO integration_webhook_outbox(event_id,event_type,payload) VALUES($1,$2,$3::jsonb)',
    [id, type, JSON.stringify(payload)]);
  return id;
}

function registerIntegrationRoutes(app, pool) {
  app.use(PREFIX, auth);

  app.get(PREFIX + '/health', async (req, res) => {
    try { await pool.query('SELECT 1'); res.json({ status: 'ok' }); }
    catch (_) { res.status(503).json({ status: 'unavailable' }); }
  });

  app.post(PREFIX + '/enquiries', async (req, res) => {
    const b = req.body || {};
    const mob = mobile(b.mobile_number), sec = mobile(b.secondary_contact);
    const y1 = String(b.academic_year_from || '').replace(/\D/g, '');
    const y2 = String(b.academic_year_to || '').replace(/\D/g, '');
    if (!text(b.student_name,150) || !/^\d{10}$/.test(mob) || !/^\d{10}$/.test(sec) ||
        mob === sec || !/^\d{4}$/.test(y1) || !/^\d{4}$/.test(y2) || Number(y2) <= Number(y1) ||
        !text(b.class_board,100)) return res.status(400).json({ error: 'Invalid enquiry fields' });
    try {
      const r = await pool.query(
        'INSERT INTO enquiries(student_name,mobile_number,class_board,school_name,subjects,academic_year_from,academic_year_to,parent_name,secondary_contact,area,mode_of_education,reference) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12) RETURNING id,enq_id,student_name,mobile_number,class_board,status,created_at',
        [text(b.student_name,150),mob,text(b.class_board,100),text(b.school_name,255),b.subjects || null,y1,y2,text(b.parent_name,150),sec,text(b.area,150),text(b.mode_of_education,100),text(b.reference,150)]);
      await enqueue(pool, 'enquiry.created', { enquiry: r.rows[0] });
      res.status(201).json({ enquiry: r.rows[0] });
    } catch (e) { console.error('Integration enquiry create:', e.message); res.status(500).json({ error: 'Could not create enquiry' }); }
  });

  app.get(PREFIX + '/enquiries', async (req, res) => {
    const q = text(req.query.q,100), st = text(req.query.status,40), mob = mobile(req.query.mobile);
    const limit = Math.min(Math.max(Number(req.query.limit) || 25,1),100);
    const vals = []; let where = 'WHERE TRUE';
    if (q) { vals.push('%' + q + '%'); where += ' AND (student_name ILIKE $' + vals.length + ' OR mobile_number ILIKE $' + vals.length + ' OR parent_name ILIKE $' + vals.length + ')'; }
    if (st) { vals.push(st); where += ' AND status = $' + vals.length; }
    if (mob) { vals.push(mob); where += ' AND mobile_number = $' + vals.length; }
    vals.push(limit);
    try {
      const r = await pool.query('SELECT id,enq_id,student_name,mobile_number,class_board,school_name,subjects,academic_year_from,academic_year_to,parent_name,secondary_contact,area,mode_of_education,reference,status,comment,reason,created_at FROM enquiries ' + where + ' ORDER BY created_at DESC LIMIT $' + vals.length, vals);
      res.json({ items: r.rows, limit: limit });
    } catch (e) { console.error('Integration enquiry search:', e.message); res.status(500).json({ error: 'Could not search enquiries' }); }
  });

  app.patch(PREFIX + '/enquiries/:id', async (req, res) => {
    const allow = { student_name:150, class_board:100, school_name:255, parent_name:150, area:150, mode_of_education:100, reference:150, comment:2000, reason:1000, status:40 };
    const fields = Object.keys(req.body || {}).filter(k => Object.prototype.hasOwnProperty.call(allow,k));
    if (req.body.mobile_number !== undefined) {
      const v = mobile(req.body.mobile_number); if (!/^\d{10}$/.test(v)) return res.status(400).json({ error:'mobile_number must be 10 digits' });
      allow.mobile_number = 10; req.body.mobile_number = v;
    }
    if (req.body.secondary_contact !== undefined) {
      const v = mobile(req.body.secondary_contact); if (!/^\d{10}$/.test(v)) return res.status(400).json({ error:'secondary_contact must be 10 digits' });
      allow.secondary_contact = 10; req.body.secondary_contact = v;
    }
    const all = fields.concat(['mobile_number','secondary_contact'].filter(k => req.body[k] !== undefined && !fields.includes(k)));
    if (!all.length) return res.status(400).json({ error:'No supported fields' });
    const vals = [], sets = [];
    all.forEach(k => { vals.push(text(req.body[k],allow[k])); sets.push(k + '=$' + vals.length); });
    vals.push(req.params.id);
    try {
      const r = await pool.query('UPDATE enquiries SET ' + sets.join(',') + ' WHERE id=$' + vals.length + ' RETURNING id,enq_id,student_name,mobile_number,class_board,status,comment,reason,created_at', vals);
      if (!r.rowCount) return res.status(404).json({ error:'Enquiry not found' });
      await enqueue(pool,'enquiry.updated',{ enquiry:r.rows[0], changed_fields:all });
      res.json({ enquiry:r.rows[0] });
    } catch (e) { console.error('Integration enquiry update:',e.message); res.status(500).json({ error:'Could not update enquiry' }); }
  });

  app.get(PREFIX + '/students', async (req,res) => {
    const id = text(req.query.student_id,30), mob = mobile(req.query.mobile);
    if (!id && !mob) return res.status(400).json({ error:'student_id or mobile is required' });
    try {
      const r = await pool.query(
        'SELECT s.roll_no AS student_id,s.name,s.phone AS student_mobile,s.class,s.board,s.mode_of_education,s.email,s.school_name,COALESCE(f.total_fee,0) AS total_agreed_fee,COALESCE(f.fee_paid,0) AS paid_amount,GREATEST(COALESCE(f.total_fee,0)-COALESCE(f.fee_paid,0),0) AS balance_amount,f.next_due FROM students s LEFT JOIN fees f ON f.roll_no=s.roll_no WHERE ($1::text IS NULL OR UPPER(TRIM(s.roll_no))=UPPER(TRIM($1))) AND ($2::text IS NULL OR RIGHT(REGEXP_REPLACE(COALESCE(s.phone,\\'\\'),\\'\\\\D\\',\\'\\',\\'g\\'),10)=$2) LIMIT 2',
        [id,mob || null]);
      if (!r.rowCount) return res.status(404).json({ error:'Student not found' });
      if (r.rowCount > 1) return res.status(409).json({ error:'Mobile matches multiple students; use student_id' });
      const s = r.rows[0];
      const subs = await pool.query('SELECT sub.subject_name FROM student_subjects ss JOIN subjects sub ON sub.subject_id=ss.subject_id WHERE ss.roll_no=$1 ORDER BY ss.subject_id',[s.student_id]);
      const par = await pool.query('SELECT parent_name,mobile_number FROM enquiries WHERE RIGHT(REGEXP_REPLACE(COALESCE(mobile_number,\\'\\'),\\'\\\\D\\',\\'\\',\\'g\\'),10)=$1 ORDER BY created_at DESC LIMIT 1',[mobile(s.student_mobile)]);
      s.subjects = subs.rows.map(x => x.subject_name); s.parent_name = par.rows[0] ? par.rows[0].parent_name : null; s.parent_mobile = par.rows[0] ? par.rows[0].mobile_number : null;
      res.json({ student:s });
    } catch (e) { console.error('Integration student lookup:',e.message); res.status(500).json({ error:'Could not retrieve student' }); }
  });

  app.get(PREFIX + '/students/:id/fees', async (req,res) => {
    try {
      const r = await pool.query('SELECT s.roll_no AS student_id,COALESCE(f.total_fee,0) AS total_agreed_fee,COALESCE(f.fee_paid,0) AS paid_amount,GREATEST(COALESCE(f.total_fee,0)-COALESCE(f.fee_paid,0),0) AS balance_amount,f.next_due FROM students s LEFT JOIN fees f ON f.roll_no=s.roll_no WHERE s.roll_no=$1',[req.params.id]);
      if (!r.rowCount) return res.status(404).json({ error:'Student not found' });
      const p = await pool.query('SELECT payment_id,amount,installment_number,paid_at,payment_method,reference FROM integration_payments WHERE roll_no=$1 ORDER BY paid_at',[req.params.id]);
      res.json({ fee:r.rows[0], installments:p.rows, installment_count:p.rowCount });
    } catch(e) { console.error('Integration fee lookup:',e.message); res.status(500).json({ error:'Could not retrieve fee details' }); }
  });

  app.post(PREFIX + '/students/:id/payments', async (req,res) => {
    const paymentId = text(req.body && req.body.payment_id,120), amount = Number(req.body && req.body.amount), installment = Number(req.body && req.body.installment_number);
    if (!paymentId || !Number.isFinite(amount) || amount <= 0 || !Number.isInteger(installment) || installment < 1) return res.status(400).json({ error:'payment_id, positive amount and installment_number required' });
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const s = await c.query('SELECT s.roll_no,s.name,s.phone,s.class,s.board,f.total_fee,f.fee_paid,f.next_due FROM students s JOIN fees f ON f.roll_no=s.roll_no WHERE s.roll_no=$1 FOR UPDATE OF f',[req.params.id]);
      if (!s.rowCount) { await c.query('ROLLBACK'); return res.status(404).json({ error:'Student or fee record not found' }); }
      const row = s.rows[0], balance = Math.max(Number(row.total_fee || 0)-Number(row.fee_paid || 0),0);
      if (amount > balance) { await c.query('ROLLBACK'); return res.status(400).json({ error:'Payment exceeds pending balance', balance_amount:balance }); }
      const date = req.body.paid_at ? new Date(req.body.paid_at) : new Date();
      if (Number.isNaN(date.getTime())) { await c.query('ROLLBACK'); return res.status(400).json({ error:'Invalid paid_at' }); }
      const p = await c.query('INSERT INTO integration_payments(payment_id,roll_no,amount,installment_number,paid_at,payment_method,reference) VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING payment_id,amount,installment_number,paid_at,payment_method,reference',
        [paymentId,row.roll_no,amount,installment,date,text(req.body.payment_method,40),text(req.body.reference,120)]);
      const f = (await c.query('UPDATE fees SET fee_paid=COALESCE(fee_paid,0)+$1 WHERE roll_no=$2 RETURNING total_fee,fee_paid,next_due',[amount,row.roll_no])).rows[0];
      const balanceNow = Math.max(Number(f.total_fee || 0)-Number(f.fee_paid || 0),0);
      const subs = await c.query('SELECT sub.subject_name FROM student_subjects ss JOIN subjects sub ON sub.subject_id=ss.subject_id WHERE ss.roll_no=$1 ORDER BY ss.subject_id',[row.roll_no]);
      const parent = await c.query('SELECT parent_name,mobile_number FROM enquiries WHERE RIGHT(REGEXP_REPLACE(COALESCE(mobile_number,\\'\\'),\\'\\\\D\\',\\'\\',\\'g\\'),10)=$1 ORDER BY created_at DESC LIMIT 1',[mobile(row.phone)]);
      const data = { student_id:row.roll_no,student_name:row.name,parent_name:parent.rows[0] ? parent.rows[0].parent_name : null,parent_mobile:parent.rows[0] ? parent.rows[0].mobile_number : null,student_mobile:row.phone,class:row.class,board:row.board,subjects:subs.rows.map(x=>x.subject_name),total_agreed_fee:Number(f.total_fee || 0),paid_amount:Number(f.fee_paid || 0),balance_amount:balanceNow,payment:p.rows[0],payment_id:paymentId,installment_count:installment,next_payment_due_date:f.next_due,admission_status:balanceNow===0 ? 'fee_paid' : 'admitted' };
      await enqueue(pool,'payment.installment_received',data);
      if (Number(row.fee_paid || 0) <= 0) await enqueue(pool,'admission.first_payment_confirmed',data);
      await c.query('COMMIT');
      res.status(201).json({ payment:p.rows[0], fee:{ total_agreed_fee:Number(f.total_fee || 0),paid_amount:Number(f.fee_paid || 0),balance_amount:balanceNow,next_due:f.next_due } });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); if (e.code==='23505') return res.status(409).json({ error:'Duplicate payment_id' }); console.error('Integration payment record:',e.message); res.status(500).json({ error:'Could not record payment' }); }
    finally { c.release(); }
  });

  app.get(PREFIX + '/students/:id/payments', async (req,res) => {
    try {
      const r = await pool.query('SELECT payment_id,amount,installment_number,paid_at,payment_method,reference FROM integration_payments WHERE roll_no=$1 ORDER BY paid_at DESC',[req.params.id]);
      res.json({ payments:r.rows });
    } catch(e) { console.error('Integration payments lookup:',e.message); res.status(500).json({ error:'Could not retrieve payments' }); }
  });
}

module.exports = { registerIntegrationRoutes, enqueue };
