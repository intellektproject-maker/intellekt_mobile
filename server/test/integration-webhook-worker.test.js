'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createIntegrationWebhookWorker}=require('../integration-webhook-worker');

test('webhook retry resends same event ID and does not alter payment ledger',async()=>{
  const originalFetch=global.fetch;
  const oldUrl=process.env.N8N_WEBHOOK_URL,oldSecret=process.env.N8N_WEBHOOK_SECRET;
  process.env.N8N_WEBHOOK_URL='https://n8n.example.test/webhook/dummy';
  process.env.N8N_WEBHOOK_SECRET='dummy-secret-for-webhook-test-0123456789';
  const row={id:1,event_id:'11111111-1111-4111-8111-111111111111',
    payload:{event_id:'11111111-1111-4111-8111-111111111111',event_type:'payment.installment_received',occurred_at:'2026-12-01T12:00:00Z',data:{payment_id:'DUMMY-PAY-1'}},attempts:0};
  const sent=[];let attempt=0;let delivered=false;
  const client={async query(sql,args){
    const q=String(sql);
    if(q.includes('SELECT id,event_id,payload,attempts'))return {rowCount:1,rows:[{...row}]};
    if(q.includes('SET attempts=$2')){row.attempts=args[1];return {rowCount:1,rows:[]};}
    if(q.includes('SET delivered_at=NOW()')){delivered=true;return {rowCount:1,rows:[]};}
    return {rowCount:0,rows:[]};
  },release(){}};
  const pool={async connect(){return client;}};
  global.fetch=async(_url,options)=>{
    sent.push({body:options.body,headers:options.headers});
    attempt++;
    return attempt===1?{ok:false,status:503}:{ok:true,status:200};
  };
  const worker=createIntegrationWebhookWorker(pool);
  try{
    await worker.dispatchOne();
    assert.equal(row.attempts,1);
    assert.equal(delivered,false);
    await worker.dispatchOne();
    assert.equal(delivered,true);
    assert.equal(sent.length,2);
    assert.equal(JSON.parse(sent[0].body).event_id,row.event_id);
    assert.equal(JSON.parse(sent[1].body).event_id,row.event_id);
    assert.equal(sent[0].headers['x-intellekt-event-id'],row.event_id);
    assert.equal(sent[1].headers['x-intellekt-event-id'],row.event_id);
    assert.equal(sent[0].body,sent[1].body,'retry payload must be identical');
  }finally{
    worker.stop();global.fetch=originalFetch;
    if(oldUrl===undefined)delete process.env.N8N_WEBHOOK_URL;else process.env.N8N_WEBHOOK_URL=oldUrl;
    if(oldSecret===undefined)delete process.env.N8N_WEBHOOK_SECRET;else process.env.N8N_WEBHOOK_SECRET=oldSecret;
  }
});
