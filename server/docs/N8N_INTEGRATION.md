# n8n / Intellekt Academy Integration

Additive integration for the existing PostgreSQL backend. Deploy and test on the TEST service only.

## Environment

Configure on the TEST backend:
- N8N_INTEGRATION_API_KEY: high-entropy secret, at least 32 characters; send as X-Integration-Key.
- N8N_WEBHOOK_URL: HTTPS n8n webhook URL receiving events.
- N8N_WEBHOOK_SECRET: random secret for HMAC-SHA256 signatures.
- STUDENT_ACTIVATION_BASE_URL: backend activation page URL, for example https://TEST-API/student-activation; API appends a one-time token in the URL fragment.
- Existing DATABASE_URL, NODE_ENV, PORT and DB pool settings remain required.

Generate secrets outside the repository (for example, openssl rand -hex 32). Never commit secrets or place the API key in a shared Postman collection or client app.

## Migration and startup

From the server directory on the TEST service, run node migrate.js, then restart using the existing server start command. The integration routes mount from server.js and the webhook worker starts with the server. Verify GET /api/integration/v1/health.

Migration adds:
- integration_payments: payment ledger with unique payment_id.
- integration_webhook_outbox: durable events and retry state.
- integration_activation_tokens: hashed, expiring, one-use activation tokens.
- An enquiry database trigger for enquiry.created and enquiry.status_updated.
- Student creation queues student.created; first confirmed payment queues admission.first_payment_confirmed.

## Authentication

All /api/integration/v1/* routes require X-Integration-Key. Use HTTPS. Do not log passwords or activation tokens.

GET /student-activation serves the built-in password setup page. The page reads the token from the URL fragment, removes it from browser history, and POSTs it to the token-only POST /student-activation/activate endpoint. It accepts a one-time token and a new password of at least 12 characters. The password is stored as a Node scrypt hash; Regular Student login supports that format and legacy student passwords.

## Endpoints

| Method | Path | Purpose |
| POST | /api/integration/v1/enquiries | Create enquiry |
| GET | /api/integration/v1/enquiries?q=&status=&mobile=&limit= | Search enquiries |
| GET | /api/integration/v1/enquiries/:id | Retrieve enquiry |
| PATCH | /api/integration/v1/enquiries/:id | Update supported fields |
| POST | /api/integration/v1/students | Create Regular Student, assign IA number, create fee record and activation link |
| GET | /api/integration/v1/students?student_id=IA... | Retrieve student |
| GET | /api/integration/v1/students?mobile=10digits | Retrieve by mobile; ambiguous matches return 409 |
| GET | /api/integration/v1/students/:id/fees | Fee summary and installment ledger |
| GET | /api/integration/v1/students/:id/payments | Payment records |
| POST | /api/integration/v1/students/:id/payments | Record confirmed payment and update fees.fee_paid |
| PATCH | /api/integration/v1/students/:id/ia-number | Update IA number and linked regular roll references transactionally |
| POST | /api/integration/v1/students/:id/activation | Create 24-hour activation link |
| POST | /student-activation/activate | Activate using token and new password |

## Payment recording

Create a Regular Student through POST /api/integration/v1/students after admission is approved. The endpoint generates a unique IA number under a transaction lock, creates subject and fee records, and returns a one-time activation link. Use dummy data in TEST first.

Call the payment endpoint only after the payment provider confirms success. payment_id must be the provider's stable unique transaction ID. Duplicate IDs return HTTP 409 and do not update fees again. Payments above the outstanding balance are rejected.

First payment queues admission.first_payment_confirmed and payment.installment_received. Later payments queue payment.installment_received. Payload includes student and parent contacts, class, board, subjects, agreed fee, paid and balance amounts, payment ID, installment, next due date and admission status.

This endpoint increments the existing aggregate fee record. Do not also manually increment fees.fee_paid for the same payment. Existing payment channels that only update the aggregate do not create a payment ledger entry; route confirmed payments through this endpoint or integrate the existing payment processor with the same ledger/outbox logic.

## Webhooks and retries

Events are persisted to the outbox. The worker retries failed HTTP/network deliveries with exponential backoff, capped at one hour. Delivery is at-least-once; n8n must deduplicate by event_id.

Headers:
- X-Intellekt-Event-Id
- X-Intellekt-Timestamp (Unix seconds)
- X-Intellekt-Signature: sha256=<hex HMAC>

Signature input is timestamp + "." + exact UTF-8 request body:
HMAC_SHA256(N8N_WEBHOOK_SECRET, timestamp + "." + rawBody)

Verify with constant-time comparison and reject stale timestamps (for example, older than five minutes). Respond 2xx only after durable acceptance.

## Sample event

{
  "event_id": "uuid",
  "event_type": "admission.first_payment_confirmed",
  "occurred_at": "ISO-8601 timestamp",
  "data": {
    "student_id": "IA123",
    "student_name": "Sample Student",
    "parent_name": "Sample Parent",
    "parent_mobile": "9000000001",
    "student_mobile": "9000000003",
    "class": "12",
    "board": "CBSE",
    "subjects": ["Maths", "Physics"],
    "total_agreed_fee": 50000,
    "paid_amount": 10000,
    "balance_amount": 40000,
    "payment_id": "gateway-payment-id",
    "installment_count": 1,
    "next_payment_due_date": "YYYY-MM-DD",
    "admission_status": "admitted"
  }
}

Enquiry events carry the enquiry record in data.enquiry. OpenAPI is server/openapi/n8n-integration.yaml. Import server/postman/n8n-integration.postman_collection.json.

## n8n workflow outline

1. Webhook node receives N8N_WEBHOOK_URL events.
2. Validate signature and timestamp in a Code node using raw body.
3. Deduplicate event_id in persistent storage.
4. Route by event_type.
5. Process enquiry created/status events.
6. On first payment, continue admission onboarding and activation.
7. On later installments, update payment tracking and send receipt/notification.
8. Return HTTP 200 after durable acceptance.

## Safe test checklist

Use TEST backend and dummy students only. Test invalid API key, duplicate payment_id, expired activation token, overpayment, duplicate IA number, mobile ambiguity and webhook retries. Do not point Postman at production or use real payment IDs in sample requests.
