'use strict';
const crypto = require('node:crypto');

function createIntegrationWebhookWorker(pool) {
  let running = false;
  let stopped = false;

  async function dispatchOne() {
    const target = process.env.N8N_WEBHOOK_URL;
    const secret = process.env.N8N_WEBHOOK_SECRET;
    if (!target || !secret || secret.length < 32 || running || stopped) return;
    let parsed;
    try { parsed = new URL(target); } catch (_) { console.error('N8N_WEBHOOK_URL is invalid'); return; }
    if (parsed.protocol !== 'https:') {
      console.error('N8N_WEBHOOK_URL must use HTTPS in production'); return;
    }
    running = true;
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const result = await client.query(
        'SELECT id,event_id,payload,attempts FROM integration_webhook_outbox WHERE delivered_at IS NULL AND next_attempt_at <= NOW() ORDER BY created_at LIMIT 1 FOR UPDATE SKIP LOCKED'
      );
      if (!result.rowCount) { await client.query('COMMIT'); return; }
      const row = result.rows[0];
      const body = JSON.stringify(row.payload);
      const timestamp = String(Math.floor(Date.now() / 1000));
      const signature = crypto.createHmac('sha256', secret).update(timestamp + '.' + body).digest('hex');
      try {
        const response = await fetch(parsed, {
          method: 'POST',
          redirect: 'error',
          headers: {
            'content-type': 'application/json',
            'x-intellekt-event-id': String(row.event_id),
            'x-intellekt-timestamp': timestamp,
            'x-intellekt-signature': 'sha256=' + signature
          },
          body: body,
          signal: AbortSignal.timeout(10000)
        });
        if (!response.ok) throw new Error('Webhook HTTP ' + response.status);
        await client.query('UPDATE integration_webhook_outbox SET delivered_at=NOW(),last_error=NULL WHERE id=$1',[row.id]);
      } catch (error) {
        const attempts = Number(row.attempts || 0) + 1;
        const delay = Math.min(3600, 30 * Math.pow(2, Math.min(attempts, 7)));
        await client.query(
          "UPDATE integration_webhook_outbox SET attempts=$2,last_error=$3,next_attempt_at=NOW()+($4 * INTERVAL '1 second') WHERE id=$1",
          [row.id, attempts, String(error.message).slice(0,1000), delay]
        );
      }
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK').catch(() => {});
      console.error('Integration webhook worker error:', error.message);
    } finally {
      client.release();
      running = false;
    }
  }

  const timer = setInterval(() => dispatchOne().catch(e => console.error('Webhook dispatcher:',e.message)), 3000);
  timer.unref();
  return { dispatchOne, stop: () => { stopped = true; clearInterval(timer); } };
}

module.exports = { createIntegrationWebhookWorker };
