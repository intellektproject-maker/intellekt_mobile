'use strict';

/*
 * Read-only view of the Admissions dashboard for the two main admins, so that
 * the app can show it without a second login.
 *
 * At login, IG001 and IG002 get a signed token. The routes below check that
 * token, read from Admissions with a login that stays on this server, and
 * return only the fields listed here. Nothing in this file can change data in
 * Admissions: apart from its own login, it only sends GET requests.
 *
 * Settings (the feature stays off until the first two are set):
 *   ADMISSIONS_USERNAME, ADMISSIONS_PASSWORD   an Admissions login
 *   ADMISSIONS_API_URL                         optional
 *   ADMISSIONS_VIEW_TOKEN_KEY                  optional signing key
 */

const crypto = require('node:crypto');
const express = require('express');

const ADMIN_IDS = new Set(['IG001', 'IG002']);
const DEFAULT_API_URL = 'https://admissions-production-71643f70.up.railway.app/api/v1';
const TOKEN_LIFETIME_MS = 30 * 24 * 60 * 60 * 1000;
const RENEW_WHEN_LEFT_MS = 15 * 24 * 60 * 60 * 1000;
const UPSTREAM_LOGIN_MS = 45 * 60 * 1000;
const UPSTREAM_TIMEOUT_MS = 15 * 1000;
const PAGE_SIZE = 50;

const STUDENT_STATUS = [
	'fee_verification_status', 'contact_sync_status',
	'whatsapp_pdf_status', 'whatsapp_group_invite_status'
];
const STUDENT = [
	'ia_number', 'student_name', 'class_grade', 'board', 'subjects', 'academic_year',
	'admission_date', 'agreed_fee', 'paid_amount', 'balance_fee', 'next_due_date'
];
const PAYMENT = [
	'ia_number', 'student_name', 'transaction_ref', 'installment_no', 'amount',
	'payment_method', 'payment_date', 'verified', 'verification_type',
	'documind_document_id', 'documind_receipt_no'
];
const FEE_ALERT = [
	'student_name', 'previous_fee_paid', 'last_seen_fee_paid', 'last_verified_status', 'updated_at'
];
const METRICS = [
	'total_students', 'paid_students', 'partially_paid_students', 'unpaid_students',
	'total_agreed_fees', 'total_collected', 'total_outstanding', 'upcoming_payments',
	'overdue_payments', 'failed_workflows', 'pending_receipts', 'pending_verifications',
	'decreased_fee_alerts'
];

const pick = (row, fields) =>
	Object.fromEntries(fields.map((field) => [field, row?.[field] ?? null]));
const pickAll = (rows, fields) => (Array.isArray(rows) ? rows.map((row) => pick(row, fields)) : []);

/** Error texts can hold a phone number or an address with a secret in it. */
function safeText(value) {
	if (!value) return null;
	return String(value)
		.replace(/https?:\/\/\S+/gi, '[link]')
		.replace(/\S+@\S+/g, '[email]')
		.replace(/\+?\d[\d\s-]{7,}\d/g, '[number]')
		.slice(0, 200);
}

const feeAlert = (row) => ({ ...pick(row, FEE_ALERT), ia_number: row.ia_number || row.roll_no || null });

// One entry for each page: where it reads from, and what it returns.
const PAGES = {
	overview: {
		from: () => '/dashboard/overview',
		shape: (data) => ({
			metrics: pick(data.metrics, METRICS),
			monthly: pickAll(data.charts?.monthly, ['month', 'admissions', 'collected']),
			by_board: pickAll(data.charts?.by_board, ['board', 'students', 'agreed', 'collected', 'pending']),
			by_class: pickAll(data.charts?.by_class, ['class_grade', 'students', 'agreed', 'collected', 'pending']),
			upcoming_dues: pickAll(data.upcoming_dues, [
				'ia_number', 'student_name', 'class_grade', 'board', 'balance_fee', 'next_due_date', 'due_status'
			]),
			alerts: (data.pending_verifications || []).map(feeAlert),
			last_checked_at: data.sync_state?.last_run_at ?? null
		})
	},
	students: {
		from: (query) => `/students?${paging(query, { archived: 'active' })}`,
		shape: (data) => ({
			total: Number(data.total) || 0,
			items: data.items.map((row) => ({
				...pick(row, [...STUDENT, ...STUDENT_STATUS]),
				has_pdf: Boolean(row.documind_document_id || row.documind_receipt_no)
			}))
		})
	},
	payments: {
		from: (query) => `/payments?${paging(query)}`,
		shape: (data) => ({
			total: Number(data.total) || 0,
			items: pickAll(data.items, PAYMENT),
			alerts: (data.detected_increases || []).map(feeAlert)
		})
	},
	receipts: {
		from: () => '/receipts',
		shape: (data) => ({
			items: pickAll(data.receipts, [
				'ia_number', 'student_name', 'class_grade', 'board', 'documind_document_id',
				'documind_receipt_no', 'document_type_label', 'doc_status', 'verification_status',
				'latest_payment_amount', 'generation_date'
			]),
			queue: (data.billing_queue || [])
				.filter((row) => row.status !== 'Completed')
				.map((row) => ({
					...pick(row, ['ia_number', 'status', 'retry_count', 'next_retry_at', 'created_at']),
					problem: safeText(row.last_error || row.error_message)
				}))
		})
	},
	groups: {
		from: () => '/groups',
		shape: (data) => ({
			// An invite link lets anyone join, so only say whether there is one.
			items: data.groups.map((row) => ({
				...pick(row, ['board', 'class_grade', 'subject', 'batch', 'is_active']),
				group_name: row.group_name?.trim() || 'No group name',
				has_link: Boolean(row.group_invite_link)
			}))
		})
	},
	systems: {
		from: () => '/integrations/status',
		shape: (data) => ({
			items: (data.integrations || []).map((row) => ({
				...pick(row, ['name', 'status', 'last_poll_at']),
				// Admissions sends its setup note for DocuMind even when that is connected.
				problem: safeText(row.last_error || (/^connected/i.test(row.status) ? null : row.missing))
			}))
		})
	}
};

function studentDetails(data) {
	const student = data.student || {};
	const latest = (rows) => (Array.isArray(rows) ? rows : []);
	return {
		student: pick(student, [
			...STUDENT, 'parent_name', 'parent_phone_masked', 'gross_fee', 'discount_amount',
			'documind_document_id', 'documind_receipt_no', 'is_archived'
		]),
		contact_status: data.contact_sync?.sync_status ?? null,
		contact_name: data.contact_sync?.contact_display_name ?? null,
		batch_group: data.batch_group?.group_name ?? null,
		group_invite: data.whatsapp_group_invite
			? {
				...pick(data.whatsapp_group_invite, ['status', 'sent_at']),
				problem: safeText(data.whatsapp_group_invite.reason)
			}
			: null,
		payments: pickAll(data.payments, PAYMENT),
		messages: latest(data.whatsapp_outbox).map((row) => ({
			...pick(row, ['template_name', 'status', 'created_at']),
			problem: safeText(row.last_error)
		})),
		alerts: latest(data.fee_verification).map(feeAlert),
		timeline: latest(data.timeline).map((row) => ({
			...pick(row, ['workflow_name', 'status', 'created_at']),
			problem: safeText(row.error_message)
		}))
	};
}

function paging(query, extra = {}) {
	const page = Math.min(Math.max(Number.parseInt(query.page, 10) || 1, 1), 1000);
	const params = new URLSearchParams({ page, page_size: PAGE_SIZE, ...extra });
	const search = typeof query.q === 'string' ? query.q.trim().slice(0, 100) : '';
	if (search) params.set('q', search);
	return params;
}

function createAdmissionsView({ pool, env = process.env, fetchImpl = fetch, now = Date.now }) {
	const apiUrl = String(env.ADMISSIONS_API_URL || DEFAULT_API_URL).replace(/\/+$/, '');
	const username = env.ADMISSIONS_USERNAME || '';
	const password = env.ADMISSIONS_PASSWORD || '';
	// The database address already holds a long random secret on this server.
	const keySource = env.ADMISSIONS_VIEW_TOKEN_KEY || env.DATABASE_URL || '';
	const enabled = Boolean(username && password && keySource);
	const key = crypto.createHmac('sha256', keySource).update('admissions-view-token-v1').digest();

	const sign = (text) => crypto.createHmac('sha256', key).update(text).digest('base64url');
	const equal = (left, right) => {
		const a = Buffer.from(String(left));
		const b = Buffer.from(String(right));
		return a.length === b.length && crypto.timingSafeEqual(a, b);
	};
	// Changing the password makes every older token stop working.
	const signatureFor = (id, expires, accountPassword) =>
		sign(JSON.stringify([id, expires, sign(`password|${accountPassword}`)]));

	/** Returns a token for the main admins, or undefined for everyone else. */
	function issueToken(rawId, accountPassword) {
		const id = String(rawId || '').trim().toUpperCase();
		if (!enabled || !ADMIN_IDS.has(id) || !accountPassword) return undefined;
		const expires = now() + TOKEN_LIFETIME_MS;
		return `${id}.${expires}.${signatureFor(id, expires, accountPassword)}`;
	}

	async function checkToken(header) {
		const match = /^Bearer (IG\d{3})\.(\d{1,16})\.([\w-]+)$/.exec(String(header || ''));
		if (!match || !ADMIN_IDS.has(match[1]) || Number(match[2]) <= now()) return null;
		const [, id, expires, signature] = match;
		const result = await pool.query(
			'SELECT password, must_reset_password FROM faculty WHERE faculty_id = $1',
			[id]
		);
		const account = result.rows[0];
		if (!account || account.must_reset_password === true) return null;
		if (!equal(signature, signatureFor(id, Number(expires), account.password))) return null;
		const renew = Number(expires) - now() < RENEW_WHEN_LEFT_MS;
		return { id, renewedToken: renew ? issueToken(id, account.password) : undefined };
	}

	let upstream = null;
	let signingIn = null;

	const call = (path, options = {}) =>
		fetchImpl(`${apiUrl}${path}`, { ...options, signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS) });

	async function upstreamToken() {
		if (upstream && upstream.until > now()) return upstream.token;
		signingIn ||= (async () => {
			const response = await call('/auth/login', {
				method: 'POST',
				headers: { 'Content-Type': 'application/json' },
				body: JSON.stringify({ username, password })
			});
			if (!response.ok) throw new Error(`Admissions login answered ${response.status}`);
			const token = (await response.json()).access_token;
			if (!token) throw new Error('Admissions login gave no token');
			upstream = { token, until: now() + UPSTREAM_LOGIN_MS };
			return token;
		})().finally(() => { signingIn = null; });
		return signingIn;
	}

	async function readUpstream(path) {
		for (let attempt = 0; ; attempt += 1) {
			const token = await upstreamToken();
			const response = await call(path, { headers: { Authorization: `Bearer ${token}` } });
			if (response.status === 401 && attempt === 0) {
				if (upstream?.token === token) upstream = null;
				continue;
			}
			if (!response.ok) {
				const error = new Error(`Admissions answered ${response.status}`);
				error.upstreamStatus = response.status;
				throw error;
			}
			return response;
		}
	}

	/** Wraps a route with the token check and the same error answers. */
	const forAdmins = (handler) => async (req, res) => {
		res.set('Cache-Control', 'no-store');
		if (!enabled) {
			return res.status(503).json({ error: 'The Admissions dashboard is not set up on the server yet.' });
		}
		try {
			const admin = await checkToken(req.headers.authorization);
			if (!admin) return res.status(401).json({ error: 'Please log in again.' });
			return await handler(req, res, admin);
		} catch (error) {
			console.error(`Admissions view error (${req.route.path}):`, error.message);
			if (error.upstreamStatus === 404) return res.status(404).json({ error: 'Not found.' });
			if (error.upstreamStatus === 403) {
				return res.status(403).json({ error: 'The Admissions login on the server cannot open this page.' });
			}
			return res.status(502).json({ error: 'Admissions is not answering. Please try again.' });
		}
	};

	const router = express.Router();

	router.get('/admin/admissions/students/:roll', forAdmins(async (req, res) => {
		if (!/^[A-Za-z0-9-]{3,40}$/.test(req.params.roll)) {
			return res.status(404).json({ error: 'Not found.' });
		}
		const response = await readUpstream(`/students/${req.params.roll}`);
		return res.json(studentDetails(await response.json()));
	}));

	router.get('/admin/admissions/pdf/:documentId', forAdmins(async (req, res) => {
		if (!/^[A-Za-z0-9_-]{6,80}$/.test(req.params.documentId)) {
			return res.status(404).json({ error: 'Not found.' });
		}
		const response = await readUpstream(`/receipts/documents/${req.params.documentId}/pdf`);
		const file = Buffer.from(await response.arrayBuffer());
		if (file.subarray(0, 5).toString() !== '%PDF-') throw new Error('The file is not a PDF');
		return res.type('application/pdf').send(file);
	}));

	router.get('/admin/admissions/:page', forAdmins(async (req, res, admin) => {
		const page = Object.hasOwn(PAGES, req.params.page) ? PAGES[req.params.page] : null;
		if (!page) return res.status(404).json({ error: 'Not found.' });
		const response = await readUpstream(page.from(req.query));
		return res.json({
			...page.shape(await response.json()),
			renewed_token: admin.renewedToken
		});
	}));

	return { router, issueToken };
}

module.exports = { createAdmissionsView };
