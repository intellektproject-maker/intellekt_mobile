'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { Client } = require('pg');
const express = require('express');
const { registerIntegrationRoutes } = require('../integration-api');

const dbUrl = process.env.INTEGRATION_TEST_DATABASE_URL;
test('isolated PostgreSQL migration, lifecycle outbox, payment idempotency and API write denial', {
  skip: !dbUrl ? 'INTEGRATION_TEST_DATABASE_URL not configured (CI uses disposable PostgreSQL)' : false
}, async () => {
  const client = new Client({ connectionString: dbUrl });
  await client.connect();
  let server;
  try {
    await client.query('CREATE EXTENSION IF NOT EXISTS pgcrypto');
    await client.query('DROP TABLE IF EXISTS integration_webhook_outbox CASCADE');
    await client.query('DROP TABLE IF EXISTS integration_payments CASCADE');
    await client.query('DROP TABLE IF EXISTS integration_activation_tokens CASCADE');
    await client.query('DROP TABLE IF EXISTS enquiries CASCADE');
    await client.query('DROP TABLE IF EXISTS students CASCADE');
    await client.query('DROP TABLE IF EXISTS fees CASCADE');
    await client.query(`CREATE TABLE enquiries(
      id BIGSERIAL PRIMARY KEY,enq_id TEXT,student_name TEXT,mobile_number TEXT,parent_name TEXT,
      secondary_contact TEXT,class_board TEXT,school_name TEXT,subjects JSONB,status TEXT,comment TEXT,reason TEXT,
      created_at TIMESTAMPTZ DEFAULT NOW())`);
    await client.query(`CREATE TABLE students(
      roll_no TEXT PRIMARY KEY,name TEXT,class TEXT,board TEXT,phone TEXT,must_reset_password BOOLEAN DEFAULT TRUE)`);
    await client.query(`CREATE TABLE fees(
      roll_no TEXT PRIMARY KEY,total_fee NUMERIC(12,2),fee_paid NUMERIC(12,2),next_due DATE)`);
    const migration = fs.readFileSync(path.join(__dirname,'..','migrations','20261202_n8n_integration.sql'),'utf8');
    await client.query(migration);
    await client.query('CREATE TABLE subjects(subject_id INTEGER PRIMARY KEY,subject_name TEXT)');
    await client.query('CREATE TABLE student_subjects(roll_no TEXT,subject_id INTEGER)');
    await client.query("INSERT INTO subjects(subject_id,subject_name) VALUES(1,'Maths'),(2,'Physics')");

    await client.query(`INSERT INTO enquiries(enq_id,student_name,mobile_number,parent_name,secondary_contact,
      class_board,school_name,subjects,status) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9)`,
      ['ENQ-DUMMY-1','Dummy Student','9000000001','Dummy Parent','9000000002',
       'Class 12 - CBSE','Dummy School',JSON.stringify(['Maths','Physics']),'Pending']);
    let events=(await client.query('SELECT event_type,payload FROM integration_webhook_outbox')).rows;
    assert(events.some(x=>x.event_type==='enquiry.created'));
    const created=events.find(x=>x.event_type==='enquiry.created').payload;
    assert.equal(created.data.enquiry.student_name,'Dummy Student');
    assert.equal(Object.hasOwn(created.data.enquiry,'password'),false);
    await client.query("UPDATE enquiries SET comment='dummy edit' WHERE id=1");
    await client.query("UPDATE enquiries SET status='Admitted' WHERE id=1");
    events=(await client.query('SELECT event_type FROM integration_webhook_outbox')).rows.map(x=>x.event_type);
    assert(events.includes('enquiry.updated'));
    assert(events.includes('enquiry.status_updated'));
    assert(events.includes('admission.confirmed'));

    await client.query("INSERT INTO students(roll_no,name,class,board,phone,must_reset_password) VALUES('IA999','Dummy Student','12','CBSE','9000000001',true)");
    await client.query("INSERT INTO fees(roll_no,total_fee,fee_paid) VALUES('IA999',50000,0)");
    await client.query("INSERT INTO student_subjects(roll_no,subject_id) VALUES('IA999',1),('IA999',2)");
    await client.query("UPDATE students SET must_reset_password=false WHERE roll_no='IA999'");
    await client.query("UPDATE fees SET roll_no='IA1000' WHERE roll_no='IA999'");
    await client.query("UPDATE students SET roll_no='IA1000' WHERE roll_no='IA999'");
    events=(await client.query('SELECT event_type FROM integration_webhook_outbox')).rows.map(x=>x.event_type);
    assert(events.includes('student.account_created'));
    assert(events.includes('student.ia_number_assigned'));
    assert(events.includes('student.account_activated'));
    assert(events.includes('student.ia_number_updated'));

    await client.query('BEGIN');
    await client.query("UPDATE fees SET fee_paid=1000 WHERE roll_no='IA1000'");
    await client.query("SELECT integration_record_confirmed_payment('DUMMY-PAY-1','IA1000',1000,1,NOW(),'TEST','dummy-ref')");
    await client.query('COMMIT');
    let fee=(await client.query("SELECT fee_paid FROM fees WHERE roll_no='IA1000'")).rows[0];
    assert.equal(Number(fee.fee_paid),1000,'ledger function must not increment existing fee_paid');
    let paymentEvents=(await client.query("SELECT event_type,payload FROM integration_webhook_outbox WHERE event_type='payment.installment_received'")).rows;
    assert.equal(paymentEvents.length,1);
    assert.equal(paymentEvents[0].payload.data.payment_transaction_id,'DUMMY-PAY-1');
    await client.query('BEGIN');
    await client.query("UPDATE fees SET fee_paid=fee_paid+1000 WHERE roll_no='IA1000'");
    await assert.rejects(client.query("SELECT integration_record_confirmed_payment('DUMMY-PAY-1','IA1000',1000,1,NOW(),'TEST','dummy-ref')"),{code:'23505'});
    await client.query('ROLLBACK');
    fee=(await client.query("SELECT fee_paid FROM fees WHERE roll_no='IA1000'")).rows[0];
    assert.equal(Number(fee.fee_paid),1000,'duplicate transaction failure must roll back aggregate fee change');
    process.env.N8N_READONLY_API_KEY='test-only-readonly-key-0123456789abcdef';
    const app=express(); app.use(express.json()); registerIntegrationRoutes(app,client);
    app.locals.integrationWebhookWorker.stop();
    server=await new Promise(resolve=>{const s=app.listen(0,'127.0.0.1',()=>resolve(s));});
    const base='http://127.0.0.1:'+server.address().port;
    const denied=await fetch(base+'/api/integration/v1/enquiries',{method:'POST',
      headers:{'X-Integration-Key':process.env.N8N_READONLY_API_KEY,'Content-Type':'application/json'},
      body:JSON.stringify({student_name:'Must not insert'})});
    assert.equal(denied.status,405);
    const count=(await client.query('SELECT COUNT(*)::int AS n FROM enquiries')).rows[0].n;
    assert.equal(count,1,'read-only API request must not change enquiry records');
  } finally {
    if(server) await new Promise(resolve=>server.close(resolve));
    await client.end();
  }
});
