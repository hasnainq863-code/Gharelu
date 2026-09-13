# Legacy UID migration planning

Servly refuses ambiguous Supabase/Firebase identity mismatches at sign-in. The local tool in `scripts/legacy_uid_migration_audit.mjs` produces a deterministic migration plan from a reviewed JSON inventory. It never connects to Firebase or Supabase and intentionally has no apply mode.

## Safe inventory shape

Prepare a read-only inventory outside production application code:

```json
{
  "supabaseUsers": [
    { "id": "target-supabase-uid", "phone": "+923001234567" }
  ],
  "firestore": {
    "users": {
      "legacy-firebase-uid": {
        "uid": "legacy-firebase-uid",
        "phoneNumber": "03001234567"
      }
    },
    "bookings": {},
    "offers": {},
    "reviews": {},
    "notifications": {},
    "worker_verifications": {},
    "worker_public_profiles": {},
    "active_booking_guards": {},
    "active_job_guards": {}
  }
}
```

Do not include access tokens, passwords, private keys, service-role keys, OTP secrets, or signing credentials. The planner never emits document values, but the input inventory must still be handled as private data.

## Dry run

```text
node scripts/legacy_uid_migration_audit.mjs --input <inventory.json> --source-uid <legacyUid> --target-uid <supabaseUid> --output <plan.json>
```

The output path must not already exist and cannot overwrite the inventory. Omitting `--output` prints the value-free plan to stdout. `--apply` is deliberately refused.

The planner refuses when:

- source and target UIDs are missing, equal, or internally inconsistent;
- the target Supabase account is missing or duplicated;
- normalized source/target phones differ;
- another Firestore profile has the same phone;
- the target Firestore profile or another target document already exists;
- either identity has an active booking/job guard or active booking;
- a source UID appears in an unclassified field;
- a deterministic offer rename would collide.

## Human-reviewed execution order

No execution command is supplied by this repository. A separately reviewed admin migration must:

1. Create and verify a fresh Firestore export.
2. Disable/freeze both identities for the short migration window.
3. Re-read every planned source/target document and refuse drift.
4. Copy singleton/user documents to the target UID without deleting sources.
5. Rename deterministic offer documents and update `acceptedOfferId` references together.
6. Update the exact ownership/reference paths recorded by the plan.
7. Verify booking, review, offer, notification, worker-profile, and rating counts.
8. Verify no source UID remains in an authoritative ownership field.
9. Only then delete source documents and re-enable the target account.

## Rollback

If any precondition or count differs, stop writes. Restore touched documents from the pre-migration export, reverse the recorded reference paths, restore deterministic offer IDs and `acceptedOfferId` values together, and keep both identities disabled until ownership is consistent. Never silently merge two populated target profiles or migrate an in-flight marketplace commitment.
