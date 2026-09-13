# Servly Phase 2 local-versus-hosted configuration report

Audit date: 2026-08-22 (Asia/Karachi)  
Hosted inspection mode: read-only  
Production writes: none

## Supabase project and migration parity

Hosted project inspected: `pyovisnvclkzqdzohawg` (`Servly`, `ap-south-1`, Postgres 17, ACTIVE_HEALTHY).

Hosted migration history exactly matched the six pre-Phase-2 local migrations:

1. `202608040001_tracking_security.sql`
2. `202608130001_tracking_rls_hardening.sql`
3. `202608130002_tracking_reconciliation_rpc.sql`
4. `202608130003_public_auth_boundary.sql`
5. `202608152100_worker_discovery_presence.sql`
6. `202608181700_tracking_reconciliation_fairness.sql`

`202608220001_release_rls_performance_hardening.sql` is local-only and has not been applied remotely.

## Edge Function parity

Eight expected hosted functions exist. Normalized hosted/local source matched completely for:

- `dispatch-notifications`;
- `process-account-deletions`;
- `reconcile-tracking-sessions`, including its shared helper.

Drift requiring review before any deployment:

- `expire-bookings`: local source is intentionally ahead with final Phase 1 expiry/cleanup behavior; shared helper matched.
- `sync-worker-discovery-authorization`: local source is intentionally ahead with cross-mode guard authorization; shared files matched.
- `check-phone`: entrypoint differs; its `deno.json` matched.
- `firebase-auth-bridge`: entrypoint differs; its `deno.json` matched.
- `sync-tracking-session`: entrypoint differs and the hosted bundle contains an older shared helper.

The last three differences predate the Phase 2 changes and block a blind all-functions deployment. Establish source authority and review semantic diffs first. No function was deployed.

## Hosted cron parity

Read-only cron metadata showed these active jobs:

- notification dispatch: every minute;
- booking/offer expiry: every minute;
- account-deletion processing: every five minutes;
- tracking reconciliation: every minute.

No cron job was changed.

## RLS and advisor findings

Hosted public tracking/discovery tables have RLS enabled. Supabase advisor reported repeated per-row `auth.uid()` evaluation and multiple permissive discovery SELECT policies; the local Phase 2 migration replaces these with cached scalar UID subqueries and one OR-equivalent discovery policy. PGlite behavior tests prove participant access, discovery bootstrap/freshness, and trusted limiter behavior are preserved.

The advisor also generically warned that `private.edge_rate_limits` lacks RLS. Direct privilege checks showed `anon`, `authenticated`, and `service_role` have neither private-schema usage nor table DML privileges, so this is not current direct client exposure. The local migration nevertheless adds non-forced RLS and repeats explicit revokes as defense in depth. `FORCE ROW LEVEL SECURITY` is intentionally not used because the owner-executed SECURITY DEFINER limiter must continue to update the table.

Hosted Auth advisor warned that leaked-password protection is disabled. Enabling it is a production Auth policy decision and was not changed during this task; it needs owner review and regression testing with Servly's phone/password flow.

## Firebase and platform parity limits

Local Firebase target is `servly-c4e80`; `firebase.json` points to the proposed Firestore rules/indexes and Storage rules. Hosted Firebase rules, indexes, App Check enforcement, Android SHA registrations, FCM delivery, and production data were not read or modified. No real Firebase parity suite was run.

Android source identifies `com.systems.servly`, while release Gradle currently selects debug signing. iOS source and generated Firebase options use `com.example.servly`; there is no iOS `GoogleService-Info.plist`, Apple push entitlement, or committed app privacy manifest. These are release handoff items, not production-verified configuration.

## Secret path/type audit

The value-minimizing audit reports no source-controlled credential blocker. It reports ignored/local private material in `.env`, `supabase/functions/.env`, and a generated `supabase/.temp/start-secrets/...` path; Git metadata confirms these paths are ignored and untracked. It also reports the local SMS test-OTP fixture by path/type and the client-distributed Firebase configs as informational. No values or matching source lines are emitted.

Remediation: keep local secret files access-restricted and outside backups/logs, clear generated `.temp` material when the local Supabase stack is no longer needed using the supported Supabase shutdown/cleanup workflow, never commit these paths, and rotate only through an explicitly approved production secret-management procedure if exposure is suspected.