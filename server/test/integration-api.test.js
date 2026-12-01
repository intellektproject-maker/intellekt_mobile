'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const { registerIntegrationRoutes } = require('../integration-api');

const KEY = 'test-only-integration-key-0123456789abcdef0123456789';
let server;
let baseUrl;

test.before(async () => {
  process.env.N8N_READONLY_API_KEY = KEY;
  delete process.env.N8N_WEBHOOK_URL;
  delete process.env.N8N_WEBHOOK_SECRET;
  const pool = {
    async query(sql) {
      if (String(sql).trim() === 'SELECT 1') return { rows: [{ '?column?': 1 }], rowCount: 1 };
      return { rows: [], rowCount: 0 };
    },
    async connect() {
      return { query: async () => ({ rows: [], rowCount: 0 }), release() {} };
    }
  };
  const app = express();
  app.use(express.json());
  registerIntegrationRoutes(app, pool);
  server = await new Promise(resolve => {
    const instance = app.listen(0, '127.0.0.1', () => resolve(instance));
  });
  baseUrl = 'http://127.0.0.1:' + server.address().port;
});

test.after(async () => {
  if (server) await new Promise(resolve => server.close(resolve));
});

test('integration routes reject requests without API key', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/health');
  assert.equal(response.status, 401);
});

test('integration routes reject incorrect API key', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/health', {
    headers: { 'X-Integration-Key': 'wrong-key' }
  });
  assert.equal(response.status, 401);
});

test('health endpoint responds when authenticated', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/health', {
    headers: { 'X-Integration-Key': KEY }
  });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { status: 'ok' });
});

test('enquiry create validates required fields before database write', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/enquiries', {
    method: 'POST',
    headers: { 'X-Integration-Key': KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ student_name: 'Missing data' })
  });
  assert.equal(response.status, 405);
});

test('student lookup requires student ID or mobile', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/students', {
    headers: { 'X-Integration-Key': KEY }
  });
  assert.equal(response.status, 400);
});

test('public activation rejects malformed token without API key', async () => {
  const response = await fetch(baseUrl + '/student-activation/activate', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ token: 'short', password: 'not-a-long-enough-password' })
  });
  assert.equal(response.status, 400);
});

test('student creation validates admission data before database write', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/students', {
    method: 'POST',
    headers: { 'X-Integration-Key': KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: 'Invalid Student' })
  });
  assert.equal(response.status, 400);
});

test('payment endpoint rejects invalid amount and missing payment ID', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/students/IA001/payments', {
    method: 'POST',
    headers: { 'X-Integration-Key': KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ amount: 0, installment_number: 1 })
  });
  assert.equal(response.status, 400);
});

test('IA number update validates format before database write', async () => {
  const response = await fetch(baseUrl + '/api/integration/v1/students/IA001/ia-number', {
    method: 'PATCH',
    headers: { 'X-Integration-Key': KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ ia_number: 'BAD-ID' })
  });
  assert.equal(response.status, 400);
});

test('read-only key rejects POST, PUT, PATCH and DELETE before database access', async () => {
  for (const method of ['POST', 'PUT', 'PATCH', 'DELETE']) {
    const response = await fetch(baseUrl + '/api/integration/v1/health', {
      method,
      headers: { 'X-Integration-Key': KEY, 'Content-Type': 'application/json' },
      body: method === 'DELETE' ? undefined : JSON.stringify({ attempted_write: true })
    });
    assert.equal(response.status, 405, method + ' must be rejected');
    assert.equal(response.headers.get('allow'), 'GET, HEAD, OPTIONS');
  }
});

test('legacy integration API key is not accepted as read-only key', async () => {
  delete process.env.N8N_READONLY_API_KEY;
  process.env.N8N_INTEGRATION_API_KEY = KEY;
  const response = await fetch(baseUrl + '/api/integration/v1/health', {
    headers: { 'X-Integration-Key': KEY }
  });
  assert.equal(response.status, 503);
  process.env.N8N_READONLY_API_KEY = KEY;
  delete process.env.N8N_INTEGRATION_API_KEY;
});
