# GenieCampus read-only integration (TEST)

Status: feature-branch implementation only. Not deployed. Migration is not applied. The external integration is read-only.

## Configuration

Set only on the isolated TEST backend:
- `N8N_READONLY_API_KEY`: dedicated random secret, minimum 32 characters.
- `N8N_WEBHOOK_URL`: approved HTTPS receiver URL.
- `N8N_WEBHOOK_SECRET`: random HMAC secret, minimum 32 characters.

Generate secrets outside Git, e.g. `openssl rand -hex 32`. Never commit secrets or place them in a browser or shared Postman collection. The legacy `N8N_INTEGRATION_API_KEY` is not accepted.

## Authentication and permissions

Every `/api/integration/v1/*` endpoint requires `X-Integration-Key: <N8N_READONLY_API_KEY>`.

The middleware rejects every method other than GET with HTTP 405 and `Allow: GET, HEAD, OPTIONS`, before a route can run. The key is not a write credential. Do not give this key to any browser code.

## Read-only endpoints

- `GET /api/integration/v1/health`
- `GET /api/integration/v1/enquiries?q=&status=&mobile=&limit=`
- `GET /api/integration/v1/enquiries/:id`
- `GET /api/integration/v1/students?student_id=IA...`
- `GET /api/integration/v1/students?mobile=10digits`
- `GET /api/integration/v1/students/:id/activation-status`
- `GET /api/integration/v1/students/:id/fees`
- `GET /api/integration/v1/students/:id/payments`

No external integration POST, PUT, PATCH or DELETE is permitted. Student lookup includes authoritative stored IA number. `admission_status` is returned as null because the current schema does not establish an authoritative admission decision field. Account status is derived from `students.must_reset_password` and is returned as `active` or `requires_password_reset`; it is not a separate activation timestamp.

Payment history reads `integration_payments` only. Until the existing staff payment workflow is connected to this ledger, it is not a complete history and payment webhooks are not available from that workflow.

## Events

Outbox events currently supported by migration triggers:
- `enquiry.created`
- `enquiry.updated`
- `enquiry.status_updated`
- `admission.confirmed` when enquiry status transitions to `Admitted` or `Admission Confirmed` (case-insensitive)
- `student.account_created`
- `student.ia_number_assigned`
- `student.ia_number_updated`
- `student.account_activated` when `must_reset_password` changes true to false

Prepared transaction hook, but not yet connected to the existing staff payment workflow:
- `integration_record_confirmed_payment(...)` writes a unique payment ledger row and `payment.installment_received` outbox event.
- It also queues `payment.full_payment_completed` when the committed fee aggregate is fully paid.
- `admission.first_payment_confirmed` is intentionally not emitted: historical aggregate balances do not prove whether a new ledger entry is a student's first lifetime payment.

Do not infer payments from aggregate `fees.fee_paid`. A confirmed payment requires a stable source transaction ID, amount, and confirmation timestamp. The staff payment handler must update `fees.fee_paid` and call the hook in the SAME database transaction. The hook never increments `fee_paid`; a duplicate transaction ID raises a unique violation and the caller's transaction must roll back, including the aggregate update. The existing staff payment process has not yet been wired to call the hook, so payment events are not end-to-end available.

## Webhook signing

Headers:
- `X-Intellekt-Event-Id`: UUID event ID
- `X-Intellekt-Timestamp`: Unix seconds
- `X-Intellekt-Signature`: `sha256=<hex>`

Signed bytes are UTF-8 `timestamp + "." + exact JSON body bytes`. HMAC-SHA256 with `N8N_WEBHOOK_SECRET`. Receiver must verify raw body, constant-time compare, reject timestamps outside a short window (recommended 300 seconds), verify header event ID equals envelope event_id, and persist event_id in a unique inbox before returning 2xx. Delivery is at-least-once; deduplicate receiver-side.

Outbox uses unique event IDs, stores delivery attempts and errors, and retries with exponential backoff. Delivery/retry behavior requires disposable-DB integration testing.

## Migration and test status

The SQL migration is additive and prepared on `feature/n8n-admission-integration`. It has not been applied. No existing records were edited. No TEST deployment or live DB end-to-end test has occurred. Approval is required before applying it to the shared TEST database.

Run unit tests in `server` with `npm ci && npm test`. Database tests must use an isolated disposable PostgreSQL database with dummy records only.

## Approval-gated TEST migration plan

Do not run this automatically as part of deployment. Before applying:
1. Obtain explicit approval for the shared TEST migration.
2. Verify the Railway project/service is the isolated TEST service and confirm the database name with `SELECT current_database()`.
3. Take a TEST database snapshot/backup.
4. Review the exact migration file and confirm the migration target is not production.
5. Apply only this additive file to the disposable or approved TEST database:
   ```sh
   psql "$TEST_DATABASE_URL" -v ON_ERROR_STOP=1 -f server/migrations/20261202_n8n_integration.sql
   ```
6. Insert dummy test records only and run the integration test plan.
7. Do not run `node migrate.js` for this change unless the team has separately reviewed every migration that command would apply.
8. Obtain separate approval before merging to `test` or deploying.

Rollback should be performed only by the database owner after checking that no TEST integration events need retention. Drop only the newly added integration triggers/functions/tables; never truncate or alter existing student, enquiry or fee tables.
