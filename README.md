# School Platform

A school management platform for parents, teachers, admins, the accounts office, the canteen and the gate.

**Status: phase 1, the backend (API + database).** The admin web portal and the Flutter parent app come next.

## What's built

| Module | Features |
|---|---|
| **Sibling discount** | Eldest pays full, every younger sibling 15% off by default. Adjustable: school-wide %, per sibling position (2nd/3rd/4th+), fixed amount instead of %, per-family override (staff/hardship) with reason, choose "eldest by age" or "highest fee pays full", which fee types it applies to, scholarship stacking (cap at max % or "greater of the two"), rounding. Policy changes are versioned by month, so bills already issued never change. Everything is audit-logged. |
| **Fee vouchers** | Monthly invoice generation (safe to re-run, never double-bills), numeric voucher numbers suited to banks and 1Bill, itemised lines showing each discount, QR on the voucher, partial payments, void with reason. |
| **Payments** | Signed (HMAC) gateway webhooks for Raast, 1Bill, JazzCash, Easypaisa and card; gateway retries are never double-counted; cash/cheque entry for the accounts office; parent notified on payment. |
| **QR student cards** | Ed25519-signed QR tokens that can't be forged; scanners verify offline using only the public key. Re-issuing a card revokes the old one. Parents can block a lost card from the app. Revocation list for offline scanners. Printable QR PNG. |
| **Attendance** | Gate, bus, library and exam scans; repeat scans within 2 minutes are ignored; parent notified ("Ahmed entered school at 7:52 AM"); student photo returned for staff to check. |
| **Wallet / canteen** | Parent top-up (credited only after the gateway confirms), daily spending limit, PIN above an amount, blocked categories and items, automatic allergy blocking from the student profile, retry-safe purchases, offline POS sync (records and flags problems instead of losing sales), parent notified on every purchase. |
| **Security** | Role-based access (admin, accountant, teacher, parent, canteen, gate), parents only see their own children, scrypt-hashed passwords and PINs, multi-tenant (`school_id` on every table), audit log. |

## Run it

Needs Node.js 22+ and PostgreSQL 14+.

```bash
cd backend
npm install
cp .env.example .env        # then fill secrets with:
npm run keys                # prints JWT_SECRET, PAYMENT_WEBHOOK_SECRET, CARD_SIGNING_KEY_B64
npm run seed                # demo school, users (password: Password123!), Khan family with 3 children
npm run dev                 # API on http://localhost:3000
npm test                    # 54 tests (needs a test DB, see TEST_DATABASE_URL in test/api.test.ts)
```

Money is stored in paisa (minor units): `1_000_000` = Rs 10,000.

## API overview

| Area | Endpoints |
|---|---|
| Auth | `POST /auth/login`, `GET /auth/me` |
| Setup (admin) | `POST /users`, `POST /classes`, `POST /fee-types`, `PATCH /fee-types/:id`, `PUT /fee-structures`, `POST /pos/items`, `GET /audit-log` |
| Families | `POST /families`, `GET /families/lookup?nationalId=`, `GET /families/:id`, `PUT /families/:id/sibling-discount` |
| Students | `POST /students`, `PATCH /students/:id`, `POST /scholarships` |
| Discount policy | `GET /settings/sibling-discount`, `PUT /settings/sibling-discount` |
| Billing | `GET /billing/preview`, `POST /billing/generate`, `GET /invoices`, `GET /invoices/:id`, `GET /invoices/:id/qr.png`, `POST /invoices/:id/void` |
| Payments | `POST /payments/webhook/:provider`, `POST /payments/manual` |
| Cards | `POST /students/:id/cards`, `POST /cards/:id/revoke`, `GET /cards/:id/qr.png`, `GET /cards/public-key`, `GET /cards/revoked` |
| Scans | `POST /scan`, `GET /students/:id/scans` |
| Wallet / POS | `GET /wallets/:id`, `PUT /wallets/:id/controls`, `POST /wallets/:id/topups`, `GET /pos/items`, `POST /pos/purchase`, `POST /pos/sync` |
| Parent app | `GET /me/children`, `GET /me/invoices`, `GET /me/notifications`, `POST /me/notifications/read` |

## Project layout

```
backend/
  migrations/001_init.sql      database schema
  src/domain/siblingDiscount.ts discount engine (pure, fully unit-tested)
  src/domain/billing.ts        invoices + payments
  src/domain/wallet.ts         wallet + canteen purchase rules
  src/lib/cardToken.ts         QR card signing / verification
  src/routes/*                 HTTP API
  test/*                       unit + end-to-end tests
```

## Not done yet (next phases)

- Real gateway adapters (Raast merchant QR / 1Bill / JazzCash / Easypaisa accounts are needed from the school's bank)
- Push worker delivering the `notifications` outbox via FCM, SMS or WhatsApp
- Admin web portal (Next.js) and parent / teacher / scanner apps (Flutter)
- Academics: timetable, homework, exams, report cards; transport GPS; HR and payroll
