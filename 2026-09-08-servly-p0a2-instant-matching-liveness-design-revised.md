# Servly P0-A2 Instant Matching Liveness Design — Revised

**Date:** 2026-09-08

## Goal

Keep an Instant booking discoverable to eligible nearby workers for its full 15-minute search lifetime even when the customer leaves Worker Search, backgrounds the app, loses connectivity, or the Worker Search widget is disposed.

## Root Cause

The current customer Worker Search screen periodically invokes `instant-worker-matching -> syncBookingMatches`. Trusted `instant_worker_matches` leases last only 25 seconds. If the customer-side refresh stops, match documents age out even while the booking remains legitimately `searching`.

P0-A1 restored the missing deployed `instant-worker-matching` function. P0-A2 removes the remaining customer-screen liveness dependency.

## Revised Architecture

Use two complementary server paths:

1. **Immediate path — unchanged**
   - Customer creates an Instant booking.
   - Worker Search immediately calls `syncBookingMatches`.
   - Nearby eligible worker matches appear without waiting for cron.

2. **Independent liveness path — new**
   - A new cron-authenticated Edge Function named `maintain-instant-matches` runs every 30 seconds.
   - It queries a bounded batch of currently searching Instant bookings.
   - It reads fresh authorized worker discovery presence from Supabase.
   - It recalculates Servly’s existing expanding-radius policy.
   - It creates/renews eligible sanitized `instant_worker_matches`.
   - It removes stale match documents for workers no longer eligible.
   - It continues until the existing 15-minute booking search deadline.

This centralizes maintenance into one server sweep instead of causing every online worker heartbeat to scan Firestore.

## Match Lease

Change the existing match lease from 25 seconds to 75 seconds.

- Server maintenance cadence: 30 seconds.
- Existing trusted presence freshness: 75 seconds.
- Match validity remains capped by the booking search deadline:
  `validUntil = min(searchDeadline, now + 75 seconds)`.

The 10-second `instant_offer_authorizations` grant remains unchanged and continues to revalidate the worker immediately before an offer.

## Security Invariants

- Existing `instant-worker-matching` remains `verify_jwt = true`.
- New `maintain-instant-matches` uses `verify_jwt = false` only because it is server-to-server.
- New maintainer must call the existing constant-time `verifyCronRequest(request)`.
- Cron provides `x-servly-cron-secret` from Supabase Vault.
- No secret value is committed to source.
- Exact customer latitude/longitude remains private and server-side.
- Match documents remain sanitized.
- Workers still cannot query private Instant `job_requests` directly.
- No Firestore rules or index changes.
- No Supabase table/RLS/schema changes.
- No Flutter worker-presence changes.
- No dependency changes.
- Existing target-worker, service, fresh-presence, radius, booking-state, and deadline checks remain enforced.
- Existing offer authorization remains independent and short-lived.

## Existing Infrastructure Reused

- Existing Firestore composite index: `status + bookingType + searchingAt`.
- Existing `FirestoreAdminClient`.
- Existing `verifyCronRequest`.
- Existing Supabase Vault secret `servly_cron_secret`.
- Existing `pg_cron` + `pg_net` setup.
- Existing worker discovery presence table and server-controlled authorization/freshness.

## Cron

Job name: `servly-maintain-instant-matches`

Schedule: `30 seconds`

Target:
`https://pyovisnvclkzqdzohawg.supabase.co/functions/v1/maintain-instant-matches`

Authentication:
`x-servly-cron-secret` loaded from Vault secret `servly_cron_secret`.

## Production Source Changes

Modify:
- `supabase/functions/instant-worker-matching/index.ts`
- `supabase/config.toml`

Create:
- `supabase/functions/maintain-instant-matches/index.ts`
- `supabase/cron/maintain_instant_matches.sql`
- `security-tests/p0a2_instant_matching_liveness_contract_test.mjs`

No Flutter production file changes.

## Verification

1. Exact source/hash preflight.
2. Timestamped backups.
3. Genuine RED contract before production source changes.
4. Minimal patch.
5. GREEN P0-A2 contract.
6. Existing worker discovery authorization/concurrency/stream-failure contracts.
7. Focused Dart analysis of unchanged matching client and worker-presence publisher.
8. Deploy only:
   - `maintain-instant-matches`
   - updated `instant-worker-matching`
9. Verify both function inventories and fail-closed unauthenticated behavior.
10. Activate cron separately through a direct reviewed Supabase SQL call.
11. Verify cron is active at `30 seconds`.
12. Two-device acceptance test with customer leaving/backgrounding Worker Search.

## Acceptance Test

- Customer creates Instant booking.
- Initial matching starts immediately.
- Customer leaves Worker Search or backgrounds app.
- More than 25 seconds elapse.
- Eligible worker remains Online with fresh presence.
- Worker still receives/retains the Instant request after the independent server sweep.
- Worker can obtain fresh offer authorization and send an offer.
- No private customer coordinates become readable to the worker.
