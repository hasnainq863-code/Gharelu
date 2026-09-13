# Servly V1 backend setup (manual)

These functions are source-complete but are not deployed or scheduled by this
repository change.

## Required server secrets

Configure these only as Supabase Edge Function secrets:

- `FIREBASE_PROJECT_ID`
- `FIREBASE_CLIENT_EMAIL`
- `FIREBASE_PRIVATE_KEY`
- `FIREBASE_STORAGE_BUCKET`
- `SERVLY_CRON_SECRET` (a new high-entropy value used only by the scheduler)

Marketplace deadlines are fixed in the trusted processor and Flutter policy:

- Instant search: 15 minutes
- Scheduled search: 30 minutes
- Pending worker offer: 10 minutes

Do not add an environment override for these marketplace safety deadlines.

`SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` are
provided by the hosted Edge Function environment. Never add any values to the
repository or Flutter build.

## Deployment order

After reviewing the source and setting secrets:

```text
npx supabase functions deploy sync-tracking-session
npx supabase functions deploy expire-bookings
npx supabase functions deploy dispatch-notifications
npx supabase functions deploy process-account-deletions
npx supabase functions deploy reconcile-tracking-sessions
```

Deploy `sync-tracking-session` before applying the tracking RLS migration.
Review `supabase/migrations/202608040001_tracking_security.sql`, then apply it
with the normal hosted migration workflow. The migration intentionally removes
old `worker_locations` policies before creating the V1 policies; it does not
delete table data.

## Scheduler

Create four authenticated Supabase Cron jobs in the Dashboard. Each must use
HTTP `POST` and send `x-servly-cron-secret: <SERVLY_CRON_SECRET>`:

- Every minute: `/functions/v1/dispatch-notifications`
- Every minute: `/functions/v1/expire-bookings`
- Every 5 minutes: `/functions/v1/process-account-deletions`
- Every minute: `/functions/v1/reconcile-tracking-sessions`

The processors claim bounded records before work. Suggested batch limits are
already enforced in code: 100 notifications, up to 100 expiring bookings per
booking type, 100 expiring offers, and 25 deletion requests per invocation.

## Firebase rules and indexes

The reviewed proposal files are referenced by `firebase.json`, but are not
deployed automatically. After manual review:

```text
firebase deploy --only firestore:rules
firebase deploy --only firestore:indexes
firebase deploy --only storage
```

FCM HTTP v1 must be enabled for the Firebase project, and the Firebase service
account must have only the Firestore, Firebase Messaging, Firebase Auth, and
Storage permissions used by these functions.
