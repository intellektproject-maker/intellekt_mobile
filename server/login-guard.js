'use strict';

/*
 * Login guard for the password and faculty routes in server.js.
 *
 * - Changing a password needs the current password. Older app versions do not
 *   send it, so a login from the same network in the last 15 minutes is also
 *   accepted for them, but not for the main admin accounts.
 * - Passwords are never returned in faculty responses.
 * - The main admin accounts cannot be created, deleted or given a new password
 *   from the faculty management screens.
 * - Repeated wrong passwords are slowed down.
 */

const crypto = require('node:crypto');
const express = require('express');

const MAIN_ADMIN_IDS = new Set(['IG001', 'IG002']);
const WINDOW_MS = 15 * 60 * 1000;
const MAX_FAILURES_PER_ID_AND_NETWORK = 10;
const MAX_FAILURES_PER_NETWORK = 200;
const MAX_FAILURES_PER_MAIN_ADMIN = 50;
const MAX_TRACKED_KEYS = 20000;

const TARGETS = {
	faculty: { sql: 'SELECT password, must_reset_password FROM faculty WHERE faculty_id = $1' },
	student: { sql: 'SELECT password, must_reset_password FROM students WHERE roll_no = $1' },
	testBatch: { sql: 'SELECT password, must_reset_password FROM test_batch_students WHERE roll_no = $1' }
};

const cleanId = (value) => String(value ?? '').trim().toUpperCase();
const isMainAdmin = (value) => MAIN_ADMIN_IDS.has(cleanId(value));

function samePassword(left, right) {
	const digest = (value) => crypto.createHash('sha256').update(String(value)).digest();
	return crypto.timingSafeEqual(digest(left), digest(right));
}

function networkOf(req) {
	return String(req.headers['x-real-ip'] || req.socket?.remoteAddress || 'unknown');
}

/** Keeps timestamps per key and forgets them after WINDOW_MS. */
function createWindow(now) {
	const entries = new Map();
	const fresh = (key) => (entries.get(key) || []).filter((time) => time > now() - WINDOW_MS);
	return {
		add(key) {
			const times = fresh(key);
			times.push(now());
			entries.delete(key);
			entries.set(key, times.slice(-MAX_FAILURES_PER_NETWORK));
			if (entries.size > MAX_TRACKED_KEYS) entries.delete(entries.keys().next().value);
		},
		count: (key) => fresh(key).length,
		clear: (key) => entries.delete(key)
	};
}

function onJson(res, callback) {
	const send = res.json.bind(res);
	res.json = (body) => {
		res.json = send;
		return send(callback(body) ?? body);
	};
}

function withoutPassword(row) {
	if (!row || typeof row !== 'object') return row;
	const { password, ...rest } = row;
	return rest;
}

/**
 * @param pool          database pool with query(sql, values)
 * @param resolveTarget (req) => 'faculty' | 'student' | 'testBatch'; it must name
 *                      the table that the password route itself will update.
 */
function createLoginGuard({ pool, resolveTarget, now = Date.now }) {
	const router = express.Router();
	const logins = createWindow(now);
	const failures = createWindow(now);

	const failureKeys = (id, network) => ({
		pair: `pair|${id}|${network}`,
		network: `network|${network}`,
		admin: `admin|${id}`
	});

	function tooManyFailures(id, network) {
		const keys = failureKeys(id, network);
		return failures.count(keys.pair) >= MAX_FAILURES_PER_ID_AND_NETWORK ||
			failures.count(keys.network) >= MAX_FAILURES_PER_NETWORK ||
			(isMainAdmin(id) && failures.count(keys.admin) >= MAX_FAILURES_PER_MAIN_ADMIN);
	}

	function addFailure(id, network) {
		const keys = failureKeys(id, network);
		failures.add(keys.pair);
		failures.add(keys.network);
		if (isMainAdmin(id)) failures.add(keys.admin);
	}

	const refuseTooMany = (res) =>
		res.status(429).json({ error: 'Too many wrong passwords. Please try again after 15 minutes.' });

	router.post(['/login', '/mobile/login'], (req, res, next) => {
		const id = cleanId(req.body?.id);
		const network = networkOf(req);
		if (tooManyFailures(id, network)) return refuseTooMany(res);

		onJson(res, (body) => {
			if (res.statusCode === 401) addFailure(id, network);
			if (res.statusCode < 400 && body?.success === true) {
				failures.clear(failureKeys(id, network).pair);
				logins.add(`${id}|${network}`);
			}
		});
		return next();
	});

	router.put(['/reset-password', '/mobile/reset-password'], async (req, res, next) => {
		const { id, newPassword, currentPassword } = req.body || {};
		if (typeof id !== 'string' || typeof newPassword !== 'string' || !id.trim() || !newPassword) {
			return res.status(400).json({ error: 'Missing required fields' });
		}
		const network = networkOf(req);
		const key = cleanId(id);
		if (tooManyFailures(key, network)) return refuseTooMany(res);

		let account;
		try {
			const target = TARGETS[resolveTarget(req)];
			// The route may use the ID as sent or in capitals, so check both.
			const result = await pool.query(target.sql, [id]);
			account = result.rows[0] || (await pool.query(target.sql, [key])).rows[0];
		} catch (error) {
			console.error('Password check failed:', error.message);
			return res.status(500).json({ error: 'Failed to reset password' });
		}

		if (currentPassword !== undefined && currentPassword !== null && currentPassword !== '') {
			if (account && samePassword(account.password, currentPassword)) return next();
			addFailure(key, network);
			return res.status(403).json({ error: 'The current password is not correct.' });
		}

		const loggedInJustNow = logins.count(`${key}|${network}`) > 0;
		const needsCurrentPassword = isMainAdmin(id) && account?.must_reset_password !== true;
		if (account && loggedInJustNow && !needsCurrentPassword) return next();

		return res.status(403).json({
			error: needsCurrentPassword
				? 'Enter your current password. Please update the app or refresh the page first.'
				: 'Please log out, log in again, and then change your password.'
		});
	});

	router.get('/faculty', (req, res, next) => {
		onJson(res, (body) => (Array.isArray(body) ? body.map(withoutPassword) : body));
		return next();
	});

	const hideSavedPassword = (res) =>
		onJson(res, (body) => (body?.faculty ? { ...body, faculty: withoutPassword(body.faculty) } : body));

	router.post('/faculty', (req, res, next) => {
		if (isMainAdmin(req.body?.faculty_id)) {
			return res.status(403).json({ error: 'This admin account cannot be created here.' });
		}
		hideSavedPassword(res);
		return next();
	});

	router.put('/faculty/:faculty_id', (req, res, next) => {
		if (isMainAdmin(req.params.faculty_id) && String(req.body?.password ?? '').trim() !== '') {
			return res.status(403).json({
				error: 'Change this admin password from the Change Password page.'
			});
		}
		hideSavedPassword(res);
		return next();
	});

	router.delete('/faculty/:faculty_id', (req, res, next) => {
		if (isMainAdmin(req.params.faculty_id)) {
			return res.status(403).json({ error: 'This admin account cannot be deleted.' });
		}
		return next();
	});

	return router;
}

module.exports = { createLoginGuard };
