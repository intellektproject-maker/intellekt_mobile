'use strict';
const crypto = require('node:crypto');
const { createIntegrationWebhookWorker } = require('./integration-webhook-worker');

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

  app.get(PREFIX + '/enquiries/:id', async (req,res) => {
    try {
      const r = await pool.query('SELECT id,enq_id,student_name,mobile_number,class_board,school_name,subjects,academic_year_from,academic_year_to,parent_name,secondary_contact,area,mode_of_education,reference,status,comment,reason,created_at FROM enquiries WHERE id=$1',[req.params.id]);
      if (!r.rowCount) return res.status(404).json({ error:'Enquiry not found' });
      res.json({ enquiry:r.rows[0] });
    } catch(e) { console.error('Integration enquiry detail:',e.message); res.status(500).json({ error:'Could not retrieve enquiry' }); }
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
      res.json({ enquiry:r.rows[0] });
    } catch (e) { console.error('Integration enquiry update:',e.message); res.status(500).json({ error:'Could not update enquiry' }); }
  });

  app.post(PREFIX + '/students', async (req,res) => {
    const b = req.body || {};
    const name = text(b.name,150), studentClass = text(b.class,50), board = text(b.board,50);
    const mode = text(b.mode_of_education,50), phone = mobile(b.phone), email = text(b.email,255);
    const school = text(b.school_name,255), subjectIds = Array.isArray(b.subject_ids) ? [...new Set(b.subject_ids.map(Number))] : [];
    const totalFee = Number(b.total_fee);
    const due = b.next_due ? String(b.next_due) : null;
    const writingDay = b.test_writing_day == null ? null : String(b.test_writing_day);
    if (!name || !studentClass || !board || !mode || !/^\d{10}$/.test(phone) ||
        !email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !school ||
        !subjectIds.length || subjectIds.some(x => !Number.isInteger(x) || x < 1) ||
        !Number.isFinite(totalFee) || totalFee < 0 ||
        (writingDay && !['Sunday','Monday','Tuesday'].includes(writingDay))) {
      return res.status(400).json({ error:'Invalid student admission fields' });
    }
    const activationBase = process.env.STUDENT_ACTIVATION_BASE_URL;
    if (!activationBase) return res.status(503).json({ error:'Student activation URL is not configured' });
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      await c.query("SELECT pg_advisory_xact_lock(hashtext('intellektacademy_regular_student_roll'))");
      const duplicate = await c.query(
        "SELECT roll_no FROM students WHERE RIGHT(REGEXP_REPLACE(COALESCE(phone,''),'[^0-9]','','g'),10)=$1 OR LOWER(email)=LOWER($2) LIMIT 1",
        [phone,email]
      );
      if (duplicate.rowCount) { await c.query('ROLLBACK'); return res.status(409).json({ error:'Student already exists', student_id:duplicate.rows[0].roll_no }); }
      const subjects = await c.query('SELECT subject_id FROM subjects WHERE subject_id=ANY($1::int[])',[subjectIds]);
      if (subjects.rowCount !== subjectIds.length) { await c.query('ROLLBACK'); return res.status(400).json({ error:'One or more subject_ids do not exist' }); }
      const last = await c.query("SELECT roll_no FROM students WHERE UPPER(TRIM(roll_no)) ~ '^IA[0-9]+
    const id = text(req.query.student_id,30), mob = mobile(req.query.mobile);
    if (!id && !mob) return res.status(400).json({ error:'student_id or mobile is required' });
    try {
      const r = await pool.query(
        "SELECT s.roll_no AS student_id,s.name,s.phone AS student_mobile,s.class,s.board,s.mode_of_education,s.email,s.school_name,TRUE AS is_admitted,COALESCE(f.total_fee,0) AS total_agreed_fee,COALESCE(f.fee_paid,0) AS paid_amount,GREATEST(COALESCE(f.total_fee,0)-COALESCE(f.fee_paid,0),0) AS balance_amount,f.next_due FROM students s LEFT JOIN fees f ON f.roll_no=s.roll_no WHERE ($1::text IS NULL OR UPPER(TRIM(s.roll_no))=UPPER(TRIM($1))) AND ($2::text IS NULL OR RIGHT(REGEXP_REPLACE(COALESCE(s.phone,''),'[^0-9]','','g'),10)=$2) LIMIT 2",
        [id,mob || null]);
      if (!r.rowCount) return res.status(404).json({ error:'Student not found' });
      if (r.rowCount > 1) return res.status(409).json({ error:'Mobile matches multiple students; use student_id' });
      const s = r.rows[0];
      const subs = await pool.query('SELECT sub.subject_name FROM student_subjects ss JOIN subjects sub ON sub.subject_id=ss.subject_id WHERE ss.roll_no=$1 ORDER BY ss.subject_id',[s.student_id]);
      const par = await pool.query("SELECT parent_name,mobile_number FROM enquiries WHERE RIGHT(REGEXP_REPLACE(COALESCE(mobile_number,''),'[^0-9]','','g'),10)=$1 ORDER BY created_at DESC LIMIT 1",[mobile(s.student_mobile)]);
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
      const parent = await c.query("SELECT parent_name,mobile_number FROM enquiries WHERE RIGHT(REGEXP_REPLACE(COALESCE(mobile_number,''),'[^0-9]','','g'),10)=$1 ORDER BY created_at DESC LIMIT 1",[mobile(row.phone)]);
      const data = { student_id:row.roll_no,student_name:row.name,parent_name:parent.rows[0] ? parent.rows[0].parent_name : null,parent_mobile:parent.rows[0] ? parent.rows[0].mobile_number : null,student_mobile:row.phone,class:row.class,board:row.board,subjects:subs.rows.map(x=>x.subject_name),total_agreed_fee:Number(f.total_fee || 0),paid_amount:Number(f.fee_paid || 0),balance_amount:balanceNow,payment:p.rows[0],payment_id:paymentId,installment_count:Number((await c.query('SELECT COUNT(*)::int AS count FROM integration_payments WHERE roll_no=$1',[row.roll_no])).rows[0].count),next_payment_due_date:f.next_due,admission_status:balanceNow===0 ? 'fee_paid' : 'admitted' };
      await enqueue(c,'payment.installment_received',data);
      if (Number(row.fee_paid || 0) <= 0) await enqueue(c,'admission.first_payment_confirmed',data);
      await c.query('COMMIT');
      res.status(201).json({ payment:p.rows[0], fee:{ total_agreed_fee:Number(f.total_fee || 0),paid_amount:Number(f.fee_paid || 0),balance_amount:balanceNow,next_due:f.next_due } });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); if (e.code==='23505') return res.status(409).json({ error:'Duplicate payment_id' }); console.error('Integration payment record:',e.message); res.status(500).json({ error:'Could not record payment' }); }
    finally { c.release(); }
  });

  app.get(PREFIX + '/students/:id/payments', async (req,res) => {
    try {
      const student = await pool.query('SELECT 1 FROM students WHERE roll_no=$1',[req.params.id]);
      if (!student.rowCount) return res.status(404).json({ error:'Student not found' });
      const r = await pool.query('SELECT payment_id,amount,installment_number,paid_at,payment_method,reference FROM integration_payments WHERE roll_no=$1 ORDER BY paid_at DESC',[req.params.id]);
      res.json({ payments:r.rows });
    } catch(e) { console.error('Integration payments lookup:',e.message); res.status(500).json({ error:'Could not retrieve payments' }); }
  });

  app.post(PREFIX + '/students/:id/activation', async (req,res) => {
    const base = process.env.STUDENT_ACTIVATION_BASE_URL;
    if (!base) return res.status(503).json({ error:'Student activation URL is not configured' });
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const student = await c.query('SELECT roll_no,name FROM students WHERE roll_no=$1 FOR UPDATE',[req.params.id]);
      if (!student.rowCount) { await c.query('ROLLBACK'); return res.status(404).json({ error:'Student not found' }); }
      const token = crypto.randomBytes(32).toString('base64url');
      const digest = crypto.createHash('sha256').update(token).digest('hex');
      const expiry = new Date(Date.now()+24*60*60*1000);
      const temporary = crypto.randomBytes(32);
      const salt = crypto.randomBytes(16);
      const derived = await new Promise((resolve,reject)=>crypto.scrypt(temporary.toString('hex'),salt,64,(err,key)=>err?reject(err):resolve(key)));
      const encoded = 'scrypt:' + salt.toString('hex') + ':' + Buffer.from(derived).toString('hex');
      await c.query('UPDATE integration_activation_tokens SET used_at=NOW() WHERE roll_no=$1 AND used_at IS NULL',[student.rows[0].roll_no]);
      await c.query('UPDATE students SET password=$1,must_reset_password=true WHERE roll_no=$2',[encoded,student.rows[0].roll_no]);
      await c.query('INSERT INTO integration_activation_tokens(roll_no,token_hash,expires_at) VALUES($1,$2,$3)',[student.rows[0].roll_no,digest,expiry]);
      await c.query('COMMIT');
      const link = new URL(base); link.hash = 'token=' + encodeURIComponent(token);
      res.status(201).json({ student_id:student.rows[0].roll_no,activation_url:link.toString(),expires_at:expiry.toISOString() });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); console.error('Integration activation link:',e.message); res.status(500).json({ error:'Could not create activation link' }); }
    finally { c.release(); }
  });

  app.patch(PREFIX + '/students/:id/ia-number', async (req,res) => {
    const next = String(req.body && req.body.ia_number || '').trim().toUpperCase();
    if (!/^IA[0-9]{3,}$/.test(next)) return res.status(400).json({ error:'IA number must be IA followed by at least 3 digits' });
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const current = await c.query('SELECT roll_no,name FROM students WHERE roll_no=$1 FOR UPDATE',[req.params.id]);
      if (!current.rowCount) { await c.query('ROLLBACK'); return res.status(404).json({ error:'Student not found' }); }
      const old = current.rows[0].roll_no;
      if (old === next) { await c.query('COMMIT'); return res.json({ student_id:next,unchanged:true }); }
      const duplicate = await c.query('SELECT 1 FROM students WHERE roll_no=$1',[next]);
      if (duplicate.rowCount) { await c.query('ROLLBACK'); return res.status(409).json({ error:'IA number already assigned' }); }
      const related = ['student_subjects','fees','marks','attendance','test_registrations','answer_sheet_requests','integration_payments'];
      for (const table of related) await c.query('UPDATE ' + table + ' SET roll_no=$1 WHERE roll_no=$2',[next,old]);
      await c.query('UPDATE students SET roll_no=$1 WHERE roll_no=$2',[next,old]);
      await enqueue(c,'student.ia_number_updated',{ previous_student_id:old,student_id:next,student_name:current.rows[0].name });
      await c.query('COMMIT');
      res.json({ previous_student_id:old,student_id:next });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); if (e.code==='23505') return res.status(409).json({ error:'IA number or related record already exists' }); console.error('Integration IA update:',e.message); res.status(500).json({ error:'Could not update IA number' }); }
    finally { c.release(); }
  });

  // Token-only public activation route. This is deliberately outside API-key middleware.
  app.post('/student-activation/activate', async (req,res) => {
    const token = String(req.body && req.body.token || '');
    const password = String(req.body && req.body.password || '');
    if (token.length < 32 || password.length < 12 || password.length > 200) return res.status(400).json({ error:'Valid token and password (12-200 characters) required' });
    const digest = crypto.createHash('sha256').update(token).digest('hex');
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const found = await c.query('SELECT id,roll_no FROM integration_activation_tokens WHERE token_hash=$1 AND used_at IS NULL AND expires_at>NOW() FOR UPDATE',[digest]);
      if (!found.rowCount) { await c.query('ROLLBACK'); return res.status(400).json({ error:'Activation token invalid or expired' }); }
      const salt = crypto.randomBytes(16);
      const derived = await new Promise((resolve,reject)=>crypto.scrypt(password,salt,64,(err,key)=>err?reject(err):resolve(key)));
      const stored = 'scrypt:' + salt.toString('hex') + ':' + Buffer.from(derived).toString('hex');
      await c.query('UPDATE students SET password=$1,must_reset_password=false WHERE roll_no=$2',[stored,found.rows[0].roll_no]);
      await c.query('UPDATE integration_activation_tokens SET used_at=NOW() WHERE id=$1',[found.rows[0].id]);
      await c.query('COMMIT');
      res.json({ success:true,student_id:found.rows[0].roll_no });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); console.error('Student activation:',e.message); res.status(500).json({ error:'Could not activate account' }); }
    finally { c.release(); }
  });

  const worker = createIntegrationWebhookWorker(pool);
  app.locals.integrationWebhookWorker = worker;
}

module.exports = { registerIntegrationRoutes, enqueue };
 ORDER BY CAST(SUBSTRING(UPPER(TRIM(roll_no)) FROM 3) AS BIGINT) DESC LIMIT 1");
      const nextNumber = last.rowCount ? Number(String(last.rows[0].roll_no).replace(/^IA/i,''))+1 : 1;
      const studentId = 'IA' + String(nextNumber).padStart(3,'0');
      const temp = crypto.randomBytes(32).toString('hex'), salt = crypto.randomBytes(16);
      const derived = await new Promise((resolve,reject)=>crypto.scrypt(temp,salt,64,(err,key)=>err?reject(err):resolve(key)));
      const encoded = 'scrypt:' + salt.toString('hex') + ':' + Buffer.from(derived).toString('hex');
      await c.query(
        'INSERT INTO students(roll_no,name,class,board,mode_of_education,phone,email,school_name,password,must_reset_password,test_writing_day) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,true,$10)',
        [studentId,name,studentClass,board,mode,phone,email,school,encoded,writingDay]
      );
      for (const subjectId of subjectIds) await c.query('INSERT INTO student_subjects(roll_no,subject_id) VALUES($1,$2)',[studentId,subjectId]);
      await c.query('INSERT INTO fees(roll_no,total_fee,fee_paid,next_due) VALUES($1,$2,0,$3)',[studentId,totalFee,due]);
      const token = crypto.randomBytes(32).toString('base64url');
      const tokenHash = crypto.createHash('sha256').update(token).digest('hex');
      const expires = new Date(Date.now()+24*60*60*1000);
      await c.query('INSERT INTO integration_activation_tokens(roll_no,token_hash,expires_at) VALUES($1,$2,$3)',[studentId,tokenHash,expires]);
      await enqueue(c,'student.created',{ student_id:studentId,student_name:name,class:studentClass,board:board });
      await c.query('COMMIT');
      const activationUrl = new URL(activationBase); activationUrl.hash = 'token=' + encodeURIComponent(token);
      res.status(201).json({ student_id:studentId,activation_url:activationUrl.toString(),activation_expires_at:expires.toISOString(),admission_status:'created_pending_activation',fee:{ total_agreed_fee:totalFee,paid_amount:0,balance_amount:totalFee,next_due:due } });
    } catch(e) {
      await c.query('ROLLBACK').catch(()=>{});
      if (e.code==='23505') return res.status(409).json({ error:'Duplicate student or linked record' });
      console.error('Integration student create:',e.message);
      res.status(500).json({ error:'Could not create student account' });
    } finally { c.release(); }
  });

  app.get(PREFIX + '/students', async (req,res) => {
    const id = text(req.query.student_id,30), mob = mobile(req.query.mobile);
    if (!id && !mob) return res.status(400).json({ error:'student_id or mobile is required' });
    try {
      const r = await pool.query(
        "SELECT s.roll_no AS student_id,s.name,s.phone AS student_mobile,s.class,s.board,s.mode_of_education,s.email,s.school_name,TRUE AS is_admitted,COALESCE(f.total_fee,0) AS total_agreed_fee,COALESCE(f.fee_paid,0) AS paid_amount,GREATEST(COALESCE(f.total_fee,0)-COALESCE(f.fee_paid,0),0) AS balance_amount,f.next_due FROM students s LEFT JOIN fees f ON f.roll_no=s.roll_no WHERE ($1::text IS NULL OR UPPER(TRIM(s.roll_no))=UPPER(TRIM($1))) AND ($2::text IS NULL OR RIGHT(REGEXP_REPLACE(COALESCE(s.phone,''),'[^0-9]','','g'),10)=$2) LIMIT 2",
        [id,mob || null]);
      if (!r.rowCount) return res.status(404).json({ error:'Student not found' });
      if (r.rowCount > 1) return res.status(409).json({ error:'Mobile matches multiple students; use student_id' });
      const s = r.rows[0];
      const subs = await pool.query('SELECT sub.subject_name FROM student_subjects ss JOIN subjects sub ON sub.subject_id=ss.subject_id WHERE ss.roll_no=$1 ORDER BY ss.subject_id',[s.student_id]);
      const par = await pool.query("SELECT parent_name,mobile_number FROM enquiries WHERE RIGHT(REGEXP_REPLACE(COALESCE(mobile_number,''),'[^0-9]','','g'),10)=$1 ORDER BY created_at DESC LIMIT 1",[mobile(s.student_mobile)]);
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
      const parent = await c.query("SELECT parent_name,mobile_number FROM enquiries WHERE RIGHT(REGEXP_REPLACE(COALESCE(mobile_number,''),'[^0-9]','','g'),10)=$1 ORDER BY created_at DESC LIMIT 1",[mobile(row.phone)]);
      const data = { student_id:row.roll_no,student_name:row.name,parent_name:parent.rows[0] ? parent.rows[0].parent_name : null,parent_mobile:parent.rows[0] ? parent.rows[0].mobile_number : null,student_mobile:row.phone,class:row.class,board:row.board,subjects:subs.rows.map(x=>x.subject_name),total_agreed_fee:Number(f.total_fee || 0),paid_amount:Number(f.fee_paid || 0),balance_amount:balanceNow,payment:p.rows[0],payment_id:paymentId,installment_count:Number((await c.query('SELECT COUNT(*)::int AS count FROM integration_payments WHERE roll_no=$1',[row.roll_no])).rows[0].count),next_payment_due_date:f.next_due,admission_status:balanceNow===0 ? 'fee_paid' : 'admitted' };
      await enqueue(c,'payment.installment_received',data);
      if (Number(row.fee_paid || 0) <= 0) await enqueue(c,'admission.first_payment_confirmed',data);
      await c.query('COMMIT');
      res.status(201).json({ payment:p.rows[0], fee:{ total_agreed_fee:Number(f.total_fee || 0),paid_amount:Number(f.fee_paid || 0),balance_amount:balanceNow,next_due:f.next_due } });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); if (e.code==='23505') return res.status(409).json({ error:'Duplicate payment_id' }); console.error('Integration payment record:',e.message); res.status(500).json({ error:'Could not record payment' }); }
    finally { c.release(); }
  });

  app.get(PREFIX + '/students/:id/payments', async (req,res) => {
    try {
      const student = await pool.query('SELECT 1 FROM students WHERE roll_no=$1',[req.params.id]);
      if (!student.rowCount) return res.status(404).json({ error:'Student not found' });
      const r = await pool.query('SELECT payment_id,amount,installment_number,paid_at,payment_method,reference FROM integration_payments WHERE roll_no=$1 ORDER BY paid_at DESC',[req.params.id]);
      res.json({ payments:r.rows });
    } catch(e) { console.error('Integration payments lookup:',e.message); res.status(500).json({ error:'Could not retrieve payments' }); }
  });

  app.post(PREFIX + '/students/:id/activation', async (req,res) => {
    const base = process.env.STUDENT_ACTIVATION_BASE_URL;
    if (!base) return res.status(503).json({ error:'Student activation URL is not configured' });
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const student = await c.query('SELECT roll_no,name FROM students WHERE roll_no=$1 FOR UPDATE',[req.params.id]);
      if (!student.rowCount) { await c.query('ROLLBACK'); return res.status(404).json({ error:'Student not found' }); }
      const token = crypto.randomBytes(32).toString('base64url');
      const digest = crypto.createHash('sha256').update(token).digest('hex');
      const expiry = new Date(Date.now()+24*60*60*1000);
      const temporary = crypto.randomBytes(32);
      const salt = crypto.randomBytes(16);
      const derived = await new Promise((resolve,reject)=>crypto.scrypt(temporary.toString('hex'),salt,64,(err,key)=>err?reject(err):resolve(key)));
      const encoded = 'scrypt:' + salt.toString('hex') + ':' + Buffer.from(derived).toString('hex');
      await c.query('UPDATE integration_activation_tokens SET used_at=NOW() WHERE roll_no=$1 AND used_at IS NULL',[student.rows[0].roll_no]);
      await c.query('UPDATE students SET password=$1,must_reset_password=true WHERE roll_no=$2',[encoded,student.rows[0].roll_no]);
      await c.query('INSERT INTO integration_activation_tokens(roll_no,token_hash,expires_at) VALUES($1,$2,$3)',[student.rows[0].roll_no,digest,expiry]);
      await c.query('COMMIT');
      const link = new URL(base); link.hash = 'token=' + encodeURIComponent(token);
      res.status(201).json({ student_id:student.rows[0].roll_no,activation_url:link.toString(),expires_at:expiry.toISOString() });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); console.error('Integration activation link:',e.message); res.status(500).json({ error:'Could not create activation link' }); }
    finally { c.release(); }
  });

  app.patch(PREFIX + '/students/:id/ia-number', async (req,res) => {
    const next = String(req.body && req.body.ia_number || '').trim().toUpperCase();
    if (!/^IA[0-9]{3,}$/.test(next)) return res.status(400).json({ error:'IA number must be IA followed by at least 3 digits' });
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const current = await c.query('SELECT roll_no,name FROM students WHERE roll_no=$1 FOR UPDATE',[req.params.id]);
      if (!current.rowCount) { await c.query('ROLLBACK'); return res.status(404).json({ error:'Student not found' }); }
      const old = current.rows[0].roll_no;
      if (old === next) { await c.query('COMMIT'); return res.json({ student_id:next,unchanged:true }); }
      const duplicate = await c.query('SELECT 1 FROM students WHERE roll_no=$1',[next]);
      if (duplicate.rowCount) { await c.query('ROLLBACK'); return res.status(409).json({ error:'IA number already assigned' }); }
      const related = ['student_subjects','fees','marks','attendance','test_registrations','answer_sheet_requests','integration_payments'];
      for (const table of related) await c.query('UPDATE ' + table + ' SET roll_no=$1 WHERE roll_no=$2',[next,old]);
      await c.query('UPDATE students SET roll_no=$1 WHERE roll_no=$2',[next,old]);
      await enqueue(c,'student.ia_number_updated',{ previous_student_id:old,student_id:next,student_name:current.rows[0].name });
      await c.query('COMMIT');
      res.json({ previous_student_id:old,student_id:next });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); if (e.code==='23505') return res.status(409).json({ error:'IA number or related record already exists' }); console.error('Integration IA update:',e.message); res.status(500).json({ error:'Could not update IA number' }); }
    finally { c.release(); }
  });

  // Token-only public activation route. This is deliberately outside API-key middleware.
  app.post('/student-activation/activate', async (req,res) => {
    const token = String(req.body && req.body.token || '');
    const password = String(req.body && req.body.password || '');
    if (token.length < 32 || password.length < 12 || password.length > 200) return res.status(400).json({ error:'Valid token and password (12-200 characters) required' });
    const digest = crypto.createHash('sha256').update(token).digest('hex');
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const found = await c.query('SELECT id,roll_no FROM integration_activation_tokens WHERE token_hash=$1 AND used_at IS NULL AND expires_at>NOW() FOR UPDATE',[digest]);
      if (!found.rowCount) { await c.query('ROLLBACK'); return res.status(400).json({ error:'Activation token invalid or expired' }); }
      const salt = crypto.randomBytes(16);
      const derived = await new Promise((resolve,reject)=>crypto.scrypt(password,salt,64,(err,key)=>err?reject(err):resolve(key)));
      const stored = 'scrypt:' + salt.toString('hex') + ':' + Buffer.from(derived).toString('hex');
      await c.query('UPDATE students SET password=$1,must_reset_password=false WHERE roll_no=$2',[stored,found.rows[0].roll_no]);
      await c.query('UPDATE integration_activation_tokens SET used_at=NOW() WHERE id=$1',[found.rows[0].id]);
      await c.query('COMMIT');
      res.json({ success:true,student_id:found.rows[0].roll_no });
    } catch(e) { await c.query('ROLLBACK').catch(()=>{}); console.error('Student activation:',e.message); res.status(500).json({ error:'Could not activate account' }); }
    finally { c.release(); }
  });

  const worker = createIntegrationWebhookWorker(pool);
  app.locals.integrationWebhookWorker = worker;
}

module.exports = { registerIntegrationRoutes, enqueue };
