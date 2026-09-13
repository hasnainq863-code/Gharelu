# Servly P0-A2 Instant Matching Liveness Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the customer Worker Search screen as a liveness dependency for Instant worker delivery.

**Architecture:** Keep customer-triggered `syncBookingMatches` for zero-wait initial matching. Add one cron-authenticated `maintain-instant-matches` Edge Function that refreshes trusted matches every 30 seconds using the same booking lifetime, expanding-radius, sanitized-request, and fresh worker-presence model.

**Tech Stack:** Flutter/Dart, Supabase Edge Functions (Deno/TypeScript), Supabase Cron (`pg_cron` + `pg_net`), Supabase Vault, Firebase Firestore REST Admin API, Node source-contract tests.

**Spec:** `2026-09-08-servly-p0a2-instant-matching-liveness-design-revised.md`

## Global Constraints

- Work in the existing `F:\servly` checkout using timestamped backups; do not create/reset/checkout Git branches or worktrees.
- No destructive Git operations.
- No dependency upgrades.
- No Firestore rules/index changes.
- No Supabase schema/table/RLS changes.
- No Flutter production source changes.
- No secret values printed or committed.
- Existing `instant-worker-matching` remains user-JWT authenticated.
- New maintainer is cron-only and must fail closed through `verifyCronRequest`.
- Exact customer GPS remains private.
- Existing 15-minute Instant search lifetime remains unchanged.
- Existing 10-second offer authorization remains unchanged.

---

### Task 1: Lock Source Authority and RED Contract

**Files:**
- Test create: `security-tests/p0a2_instant_matching_liveness_contract_test.mjs`
- Read-only authority: `supabase/functions/instant-worker-matching/index.ts`
- Read-only authority: `supabase/functions/_shared/firebase_admin.ts`
- Read-only authority: `firestore.indexes.proposed.json`
- Read-only authority: `supabase/config.toml`

**Interfaces:**
- Consumes: current Instant matching implementation and cron helper.
- Produces: a contract that fails specifically because the maintainer is absent and the lease is still 25 seconds.

- [ ] Back up existing authoritative files into `backups/P0A2_<timestamp>/`.
- [ ] Create the source-contract test.
- [ ] Run `node security-tests/p0a2_instant_matching_liveness_contract_test.mjs`.
- [ ] Verify RED fails with `maintainer Edge Function must exist`, not with a syntax/path error.

### Task 2: Extend Instant Match Lease

**Files:**
- Modify: `supabase/functions/instant-worker-matching/index.ts`

**Interfaces:**
- Consumes: existing customer `syncBookingMatches` flow.
- Produces: `matchAuthorizationLifetimeMs = 75 * 1000`.

- [ ] Replace exactly one `25 * 1000` match-lease declaration with `75 * 1000`.
- [ ] Preserve `instantSearchLifetimeMs = 15 * 60 * 1000`.
- [ ] Preserve `offerAuthorizationLifetimeMs = 10 * 1000`.
- [ ] Do not change user authentication or matching eligibility logic.

### Task 3: Add Cron-Authenticated Match Maintainer

**Files:**
- Create: `supabase/functions/maintain-instant-matches/index.ts`

**Interfaces:**
- Consumes: `FirestoreAdminClient`, `verifyCronRequest`, Supabase service-role server environment, `worker_discovery_presence`.
- Produces: a bounded 30-second maintenance sweep that upserts/removes trusted `instant_worker_matches`.

- [ ] Require POST.
- [ ] Require `verifyCronRequest(request)`.
- [ ] Query only `status=searching`, `bookingType=instant`, `searchingAt > now-15m`, limited to 100.
- [ ] Cache fresh discovery presence by service within each invocation.
- [ ] Reuse the existing radius ladder: 0.5/1/2/3/4/5/6 km.
- [ ] Point-read and validate the matching `job_requests/{bookingId}`.
- [ ] Honor `targetWorkerId`.
- [ ] Exclude the customer from eligible workers.
- [ ] Create only sanitized match payloads.
- [ ] Cap match lease at `min(searchDeadline, now+75s)`.
- [ ] Delete stale match docs no longer eligible.
- [ ] Return bounded operational counts without private data.

### Task 4: Add Function Configuration and Cron Source

**Files:**
- Modify: `supabase/config.toml`
- Create: `supabase/cron/maintain_instant_matches.sql`

**Interfaces:**
- Produces: explicit server-only function configuration and reviewed cron SQL.

- [ ] Append `[functions.maintain-instant-matches]`.
- [ ] Set `verify_jwt = false`.
- [ ] Preserve `instant-worker-matching` JWT verification.
- [ ] Create SQL scheduling `servly-maintain-instant-matches` every `30 seconds`.
- [ ] Use `x-servly-cron-secret` loaded from Vault `servly_cron_secret`.
- [ ] Do not store the secret value in SQL.

### Task 5: GREEN and Regression Gates

**Files:**
- Test: new P0-A2 contract.
- Test: `security-tests/worker_discovery_authorization_contract_test.mjs`
- Test: `security-tests/phase3b_discovery_concurrency_contract_test.mjs`
- Test: `security-tests/phase3b_discovery_stream_failure_contract_test.mjs`

**Interfaces:**
- Produces: local evidence that backend liveness changed without weakening worker presence or privacy architecture.

- [ ] Run the P0-A2 contract and require PASS.
- [ ] Run the three discovery contracts and require PASS.
- [ ] Run focused Dart analyze on:
  - `instant_worker_matching_service.dart`
  - `worker_presence_publisher.dart`
- [ ] Verify Firestore index file is unchanged.

### Task 6: Deploy Only the Two Edge Functions

**Files:**
- Remote deploy: `maintain-instant-matches`
- Remote deploy: `instant-worker-matching`

**Interfaces:**
- Produces: deployed maintainer endpoint and updated 75-second immediate matcher.

- [ ] Confirm Supabase project access.
- [ ] Verify `maintain-instant-matches` is not already deployed before first deployment.
- [ ] Deploy maintainer using `--use-api --no-verify-jwt`.
- [ ] Deploy updated `instant-worker-matching` using `--use-api` with JWT verification preserved.
- [ ] Re-read function inventory.
- [ ] Require both functions ACTIVE.
- [ ] Probe maintainer without cron secret and require HTTP 401.
- [ ] Probe Instant matching without user JWT and require HTTP 401.

### Task 7: Activate and Verify Cron

**Files:**
- Source: `supabase/cron/maintain_instant_matches.sql`
- Remote DB: `cron.job`

**Interfaces:**
- Produces: one active `servly-maintain-instant-matches` job scheduled every 30 seconds.

- [ ] Execute the reviewed SQL through direct Supabase SQL tooling.
- [ ] Query `cron.job` for exact name, schedule, active state and target URL.
- [ ] Confirm schedule equals `30 seconds`.
- [ ] Confirm only one job with that name exists.
- [ ] Do not reveal Vault secret values.

### Task 8: Two-Device Acceptance

- [ ] Customer creates an Instant booking.
- [ ] Confirm worker can initially receive it.
- [ ] Customer leaves/backgrounds Worker Search.
- [ ] Wait beyond 25 seconds and at least one 30-second cron sweep.
- [ ] Worker must still see/receive the request.
- [ ] Worker sends offer.
- [ ] Customer receives offer.
- [ ] Confirm no exact customer location is exposed pre-acceptance.
