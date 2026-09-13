# Servly backend deployment and rollback runbook

Prepared: 2026-08-22 (Asia/Karachi)  
Status: commands prepared only; none executed against production

This runbook is an approval checklist, not authorization to deploy. Use a reviewed maintenance/change window and independently confirm project selection before every mutating command.

## Required secret names (names only)

Hosted-provided Supabase inputs: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`.

Servly-managed Edge Function inputs: `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`, `FIREBASE_STORAGE_BUCKET`, `SERVLY_CRON_SECRET`. `FIREBASE_STORAGE_BUCKET` is retained for deletion-time cleanup of legacy Firebase worker-verification objects; current uploads use Supabase storage. The notification processor also reads `NOTIFICATION_PROCESSING_LEASE_MINUTES` as an optional bounded tuning input.

Never place values in Flutter build arguments, reports, shell history, tickets, or this repository. Verify presence through the provider's secret-name listing only.

## Preflight and immutable rollback capture

1. Obtain explicit owner approval and name the Firebase project `servly-c4e80` and Supabase project `pyovisnvclkzqdzohawg` in the change ticket.
2. Re-run all local gates from `reports/02_phase2_report.md` on the exact release commit/worktree.
3. Export current hosted Firestore/Storage rules and record current composite indexes through approved read-only tooling. Preserve those exact remote-before artifacts outside the repository; do not assume an old local snapshot equals production.
4. Confirm Supabase backups/PITR and capture read-only migration history, policies, function versions/hashes, secret names, and cron definitions.
5. Reconcile the pre-existing `check-phone`, `firebase-auth-bridge`, and `sync-tracking-session` hosted/local source drift. Do not deploy all functions until source authority is established.
6. Install/authenticate the Supabase CLI on the release operator machine. It was not installed in this Windows audit environment.

## Firebase change sequence

The configured Firebase deployment artifacts are `firestore.rules.proposed` and `firestore.indexes.proposed.json`. Firebase Storage client rules are not part of the current release path; current booking-photo and worker-verification uploads use Supabase storage functions.

```text
firebase use servly-c4e80
firebase deploy --only firestore:rules
firebase deploy --only firestore:indexes
```

Deploy Firestore rules first and verify expected allow/deny smoke tests with dedicated non-production test accounts. Deploy indexes only when the reviewed index artifact actually changed or a verified query requires them. Do not deploy Firebase Storage, Hosting, or unrelated services. Firebase CLI rule deployment overwrites console rules, which is why remote-before capture is mandatory.

Rollback: deploy the exact captured remote-before rules/Storage rules with an isolated rollback `firebase.json`. Leave newly created additive indexes in place unless an index is proven harmful; index deletion is a separate reviewed action. Re-run smoke tests after rollback.

## Supabase database sequence

Expected pending migration: `202608220001_release_rls_performance_hardening.sql` only.

```text
supabase link --project-ref pyovisnvclkzqdzohawg
supabase db push --linked --dry-run
supabase db push --linked
```

The dry run must list only the expected Phase 2 migration. Stop on any extra/missing history entry. After apply, verify:

- non-forced RLS is enabled on `private.edge_rate_limits`;
- `anon`, `authenticated`, and `service_role` still have no direct private-schema/table access;
- exactly one authenticated discovery SELECT policy exists;
- participant tracking reads/writes and worker discovery bootstrap/fresh-row visibility behave as the local PGlite suite proves;
- `public.servly_consume_edge_rate_limit` still works through its SECURITY DEFINER path.

Database rollback must be a new reviewed forward migration, not migration-history repair. Recreate the previous policy definitions from the six immutable earlier migrations and disable the added private-table RLS only if investigation proves it causal. Test the rollback migration in PGlite/local Postgres first. Do not drop tracking/discovery data.

## Edge Function sequence

Because several unrelated functions have unresolved drift, deploy only the two intentionally changed functions after reviewing their hosted diffs:

```text
supabase functions deploy expire-bookings --project-ref pyovisnvclkzqdzohawg --use-api
supabase functions deploy sync-worker-discovery-authorization --project-ref pyovisnvclkzqdzohawg --use-api
```

Per-function JWT verification is already declared in `supabase/config.toml`; do not casually override it with CLI flags. Verify function version/hash, authentication behavior, bounded processing, and logs without logging request credentials or user content.

Rollback: redeploy the exact captured hosted-before bundle for the affected function. The worker guard remains the immediate double-booking authority if offer cleanup is delayed. Do not delete functions or use `--prune`.

## Cron verification

Only after the reviewed `expire-bookings` deployment, run `supabase/manual/20260821_v1_one_minute_expiry_cron.sql` through an approved database workflow. It must find the existing named job and leave it active on `* * * * *`. Confirm all four expected jobs and no duplicates. Rollback by restoring the exact captured prior schedule; do not recreate the HTTP command or secret in ad-hoc SQL.

## Monitoring and stop conditions

Monitor rule denials, auth bridge errors, expiry queue depth, withdrawn-offer cleanup retries, discovery authorization failures, notification leases/delivery outcomes, tracking reconciliation, and rate-limit RPC errors. Stop/rollback on elevated authorization denials, two accepted bookings for one worker, self-service acceptance, stale-offer acceptance, discovery leakage, tracking access by a nonparticipant, or sustained processor failures.

App Check enforcement is not prepared for immediate activation. Inventory registered Android/iOS apps, release SHA certificates, debug/release clients, and metrics first; deploy client support before enforcement and use a staged monitor-then-enforce plan.

Official command references used for this preparation:

- https://firebase.google.com/docs/cli
- https://firebase.google.com/docs/rules/manage-deploy
- https://supabase.com/docs/reference/cli/supabase-orgs-list
- https://supabase.com/docs/guides/functions/deploy