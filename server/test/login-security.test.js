'use strict';

// Runs without a database or network: both are replaced by fakes.
const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const { createLoginGuard } = require('../login-guard');
const { createAdmissionsView } = require('../admissions-view');

const DAY = 24 * 60 * 60 * 1000;

async function start(t, { env } = {}) {
	const state = {
		now: 1_800_000_000_000,
		accounts: {
			IG001: { password: 'admin-pw', must_reset_password: false },
			IG005: { password: 'faculty-pw', must_reset_password: false },
			'27IA009': { password: 'student-pw', must_reset_password: true }
		},
		changed: [],
		upstream: [],
		upstreamLogins: 0,
		rejectUpstreamTokens: new Set(),
		upstreamDown: false
	};
	const now = () => state.now;
	const pool = {
		query: async (sql, [id]) => {
			const wanted = sql.includes('FROM faculty') ? id.startsWith('IG') : id.includes('IA');
			return { rows: wanted && state.accounts[id] ? [state.accounts[id]] : [] };
		}
	};
	const fetchImpl = async (url, options) => {
		state.upstream.push(url);
		if (state.upstreamDown) throw new Error('offline');
		const reply = (status, body) => ({ ok: status < 400, status, json: async () => body });
		if (url.endsWith('/auth/login')) {
			assert.deepEqual(JSON.parse(options.body), { username: 'reader', password: 'reader-pw' });
			state.upstreamLogins += 1;
			return reply(200, { access_token: `up-${state.upstreamLogins}` });
		}
		if (state.rejectUpstreamTokens.has(options.headers.Authorization)) return reply(401, {});
		if (url.endsWith('/pdf')) {
			return {
				ok: true, status: 200,
				arrayBuffer: async () => Buffer.from(url.includes('broken') ? '<html>' : '%PDF-1.4')
			};
		}
		if (url.endsWith('/students/NOPE')) return reply(404, {});
		if (url.endsWith('/integrations/status')) {
			if (state.systems) return reply(200, { integrations: state.systems });
			return reply(403, {});
		}
		if (url.endsWith('/groups')) {
			return reply(200, {
				groups: [{ group_name: 'G', group_invite_link: 'https://chat.test/abc' }, { group_name: '' }]
			});
		}
		if (url.endsWith('/receipts')) {
			return reply(200, {
				receipts: [{ ia_number: '27IA003', parent_name: 'Parent' }],
				billing_queue: [
					{ status: 'Completed' },
					{ status: 'Failed', payload: 'Parent', last_error: 'No +91 90000 00000 at https://x.test/?key=s a@b.test' }
				]
			});
		}
		if (url.endsWith('/dashboard/overview')) {
			return reply(200, {
				metrics: { total_students: 3, test_records_excluded: 9 },
				students: [{ parent_name: 'Parent' }], integration_modes: { a: 1 },
				pending_verifications: [{ roll_no: '27IA004', fee_id: 77 }],
				sync_state: { last_run_at: '2027-01-01T12:26:00Z', baseline_max_fee_id: 77 }
			});
		}
		if (url.endsWith('/students/27IA003')) {
			return reply(200, {
				student: {
					ia_number: '27IA003', parent_name: 'Parent', parent_phone: '+910000000000',
					parent_phone_masked: '+91******0000', activation_token_hash: 'hash'
				},
				payments: [{ amount: 5, notes: 'private' }],
				timeline: [{ workflow_name: 'w', error_message: 'call 9000000000' }]
			});
		}
		return reply(200, {
			total: 1,
			items: [{
				ia_number: '27IA003', student_name: 'Asha R', whatsapp_pdf_status: 'read',
				parent_phone: '+910000000000', parent_name: 'Parent',
				documind_document_id: 'doc-1'
			}]
		});
	};
	const status = createAdmissionsView({
		pool, fetchImpl, now,
		env: env || { ADMISSIONS_USERNAME: 'reader', ADMISSIONS_PASSWORD: 'reader-pw', DATABASE_URL: 'secret' }
	});

	const app = express();
	app.use(express.json());
	app.use(createLoginGuard({
		pool, now,
		resolveTarget: (req) => (req.body.role === 'student' ? 'student' : 'faculty')
	}));
	app.use(status.router);
	app.post('/login', (req, res) => {
		const id = String(req.body.id).toUpperCase();
		const account = state.accounts[id];
		if (!account || account.password !== req.body.password) {
			return res.status(401).json({ error: 'Invalid credentials' });
		}
		return res.json({ success: true, id, token: status.issueToken(id, account.password) });
	});
	app.put('/reset-password', (req, res) => {
		state.changed.push(req.body.id);
		res.json({ success: true });
	});
	app.get('/faculty', (req, res) => res.json([{ faculty_id: 'IG001', password: 'admin-pw' }]));
	const saved = (req, res) => res.json({ message: 'ok', faculty: { faculty_id: 'x', password: 'p' } });
	app.post('/faculty', saved);
	app.put('/faculty/:faculty_id', saved);
	app.delete('/faculty/:faculty_id', saved);

	const server = app.listen(0, '127.0.0.1');
	await new Promise((resolve) => server.once('listening', resolve));
	t.after(() => server.close());
	const base = `http://127.0.0.1:${server.address().port}`;
	const call = async (method, path, body, headers = {}) => {
		const response = await fetch(base + path, {
			method,
			headers: { 'Content-Type': 'application/json', ...headers },
			body: body && JSON.stringify(body)
		});
		return { code: response.status, body: await response.json() };
	};
	const login = (id, password, ip = '1.1.1.1') =>
		call('POST', '/login', { id, password }, { 'X-Real-IP': ip });
	const reset = (id, extra = {}, ip = '1.1.1.1') =>
		call('PUT', '/reset-password', { id, role: 'faculty', newPassword: 'new-pw', ...extra }, { 'X-Real-IP': ip });
	const read = (token, query = 'students') =>
		call('GET', `/admin/admissions/${query}`, undefined, token ? { Authorization: `Bearer ${token}` } : {});
	const file = async (token, path) => (await fetch(`${base}/admin/admissions/${path}`, {
		headers: { Authorization: `Bearer ${token}` }
	})).text();
	return { state, call, login, reset, read, file };
}

test('a stranger cannot change a password', async (t) => {
	const { state, reset } = await start(t);
	for (const id of ['IG001', 'ig001', ' IG001 ', 'IG005', 'IG999']) {
		assert.equal((await reset(id)).code, 403, id);
	}
	assert.equal((await reset('IG001', { currentPassword: 'guess' })).code, 403);
	assert.equal((await reset('27IA009', { role: 'student' })).code, 403);
	assert.equal((await reset(['IG001'])).code, 400);
	assert.deepEqual(state.changed, []);
});

test('the current password allows the change', async (t) => {
	const { state, reset } = await start(t);
	assert.equal((await reset('IG001', { currentPassword: 'admin-pw' })).code, 200);
	assert.equal((await reset('IG005', { currentPassword: 'faculty-pw' })).code, 200);
	assert.deepEqual(state.changed, ['IG001', 'IG005']);
});

test('older apps can change it just after login, except a main admin', async (t) => {
	const { state, login, reset } = await start(t);
	await login('IG005', 'faculty-pw');
	assert.equal((await reset('IG005', {}, '2.2.2.2')).code, 403, 'other network');
	assert.equal((await reset('IG005')).code, 200);
	state.now += 16 * 60 * 1000;
	assert.equal((await reset('IG005')).code, 403, 'too late');

	await login('27IA009', 'student-pw');
	assert.equal((await reset('27IA009', { role: 'student' })).code, 200);

	await login('IG001', 'admin-pw');
	assert.equal((await reset('IG001')).code, 403);
	state.accounts.IG001.must_reset_password = true;
	assert.equal((await reset('IG001')).code, 200, 'forced first change');
});

test('repeated wrong passwords are stopped, then allowed again', async (t) => {
	const { state, login, reset } = await start(t);
	for (let i = 0; i < 10; i += 1) assert.equal((await login('IG001', 'x')).code, 401);
	assert.equal((await login('IG001', 'admin-pw')).code, 429);
	assert.equal((await reset('IG001', { currentPassword: 'admin-pw' })).code, 429);
	assert.equal((await login('IG005', 'faculty-pw')).code, 200, 'others can still log in');
	state.now += 16 * 60 * 1000;
	assert.equal((await login('IG001', 'admin-pw')).code, 200);
});

test('faculty answers hide passwords and the main admins are protected', async (t) => {
	const { call } = await start(t);
	assert.deepEqual((await call('GET', '/faculty')).body, [{ faculty_id: 'IG001' }]);
	assert.deepEqual((await call('GET', '/Faculty/')).body, [{ faculty_id: 'IG001' }]);
	assert.equal((await call('POST', '/faculty', { faculty_id: 'ig002', password: 'x' })).code, 403);
	assert.equal((await call('PUT', '/faculty/IG001', { password: 'x' })).code, 403);
	assert.equal((await call('PUT', '/faculty/%49G001', { password: 'x' })).code, 403);
	assert.equal((await call('DELETE', '/faculty/IG001')).code, 403);
	for (const [method, path] of [['PUT', '/faculty/IG001'], ['PUT', '/faculty/IG005'], ['POST', '/faculty']]) {
		const answer = await call(method, path, { faculty_id: 'IG009', name: 'x' });
		assert.equal(answer.code, 200);
		assert.deepEqual(answer.body.faculty, { faculty_id: 'x' });
	}
});

test('only the main admins get a token, and it returns only safe fields', async (t) => {
	const { state, login, read } = await start(t);
	assert.equal((await login('IG005', 'faculty-pw')).body.token, undefined);
	const { token } = (await login('IG001', 'admin-pw')).body;

	const answer = await read(token, 'students?q=asha&page=2');
	assert.equal(answer.code, 200);
	assert.equal(answer.body.items[0].student_name, 'Asha R');
	assert.equal(answer.body.items[0].has_pdf, true);
	assert.equal(answer.body.renewed_token, undefined);
	assert.doesNotMatch(JSON.stringify(answer.body), /\+91|Parent|doc-1|up-1|reader/);
	assert.match(state.upstream.at(-1), /page=2.*q=asha/);
});

test('every page returns only its listed fields', async (t) => {
	const { state, login, read } = await start(t);
	const { token } = (await login('IG001', 'admin-pw')).body;

	const overview = (await read(token, 'overview')).body;
	assert.equal(overview.metrics.total_students, 3);
	assert.equal(overview.alerts[0].ia_number, '27IA004');
	assert.equal(overview.last_checked_at, '2027-01-01T12:26:00Z');
	assert.doesNotMatch(JSON.stringify(overview), /Parent|excluded|integration|77/);

	const receipts = (await read(token, 'receipts')).body;
	assert.equal(receipts.queue.length, 1);
	assert.equal(receipts.queue[0].problem, 'No [number] at [link] [email]');
	assert.doesNotMatch(JSON.stringify(receipts), /Parent/);

	const groups = (await read(token, 'groups')).body;
	assert.equal(groups.items[0].has_link, true);
	assert.equal(groups.items[0].group_name, 'G');
	assert.equal(groups.items[1].group_name, 'No group name');
	assert.doesNotMatch(JSON.stringify(groups), /chat\.test/);

	const details = (await read(token, 'students/27IA003')).body;
	assert.equal(details.student.parent_phone_masked, '+91******0000');
	assert.equal(details.timeline[0].problem, 'call [number]');
	assert.doesNotMatch(JSON.stringify(details), /0000000000|hash|private/);

	assert.equal((await read(token, 'students/NOPE')).code, 404);
	assert.equal((await read(token, 'systems')).code, 403);
	state.systems = [
		{ name: 'DocuMind AI', status: 'Connected', missing: 'API key required.' },
		{ name: 'WATI', status: 'Not configured', missing: 'Key missing.' },
		{ name: 'GenieCampus', status: 'Polling Active', last_error: 'Timed out', missing: null }
	];
	const systems = (await read(token, 'systems')).body;
	assert.deepEqual(systems.items.map((row) => row.problem), [null, 'Key missing.', 'Timed out']);
	for (const path of ['nothing', 'constructor', 'pdf/a%2Fb..%2Fstudents']) {
		assert.equal((await read(token, path)).code, 404, path);
	}
	const before = state.upstream.length;
	assert.equal((await read(token, 'students/..%2F..%2Fgroups')).code, 404);
	assert.equal(state.upstream.length, before);
});

test('PDF files need the token and must really be PDFs', async (t) => {
	const { login, read, file } = await start(t);
	const { token } = (await login('IG001', 'admin-pw')).body;
	assert.equal((await read(undefined, 'pdf/doc-123')).code, 401);
	assert.equal(await file(token, 'pdf/doc-123'), '%PDF-1.4');
	assert.equal((await read(token, 'pdf/broken-1')).code, 502);
});

test('false, changed and old tokens are refused', async (t) => {
	const { state, login, read } = await start(t);
	const { token } = (await login('IG001', 'admin-pw')).body;
	const [id, expires, signature] = token.split('.');
	for (const bad of [
		undefined, 'IG001', `${id}.${expires}.x`, `IG002.${expires}.${signature}`,
		`${id}.${Number(expires) + 1}.${signature}`, `IG005.${expires}.${signature}`
	]) {
		assert.equal((await read(bad)).code, 401, String(bad));
	}
	assert.deepEqual(state.upstream, []);

	state.now += 20 * DAY;
	const renewed = (await read(token)).body.renewed_token;
	assert.ok(renewed);
	state.now += 11 * DAY;
	assert.equal((await read(token)).code, 401, 'expired');
	assert.equal((await read(renewed)).code, 200);
	state.accounts.IG001.password = 'changed';
	assert.equal((await read(renewed)).code, 401, 'password was changed');
});

test('an old Admissions login is renewed once, and a failure is reported', async (t) => {
	const { state, login, read } = await start(t);
	const { token } = (await login('IG001', 'admin-pw')).body;
	await read(token);
	await read(token);
	assert.equal(state.upstreamLogins, 1);
	state.rejectUpstreamTokens.add('Bearer up-1');
	assert.equal((await read(token)).code, 200);
	assert.equal(state.upstreamLogins, 2);
	state.upstreamDown = true;
	assert.equal((await read(token)).code, 502);
});

test('the feature is off until it is set up', async (t) => {
	const { login, read } = await start(t, { env: { DATABASE_URL: 'secret' } });
	assert.equal((await login('IG001', 'admin-pw')).body.token, undefined);
	assert.equal((await read('IG001.1.x')).code, 503);
});
