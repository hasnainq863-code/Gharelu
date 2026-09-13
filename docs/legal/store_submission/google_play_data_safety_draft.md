# Google Play Data Safety Draft - Servly

Status: **DRAFT - NOT SUBMITTED**
Prepared: 20 August 2026

This is a working mapping, not a final Play Console answer. Re-check the exact release build and every SDK immediately before submission.

## URLs

Privacy Policy:
https://servly-c4e80.web.app/privacy

Account deletion web resource:
https://servly-c4e80.web.app/delete-account

## Draft data-type mapping

| Google Play category | Draft state | Servly evidence/use | Primary purposes to verify |
|---|---|---|---|
| Personal info - Name | LIKELY COLLECTED | Customer/worker profile identity | App functionality; Account management; Fraud prevention/security |
| Personal info - Phone number | COLLECTED | Phone-based account/authentication | Account management; App functionality; Security |
| Personal info - User IDs | COLLECTED | Firebase/Supabase/internal account identifiers | Account management; App functionality; Security |
| Personal info - Address | COLLECTED | Profile/permanent address and booking/service address | App functionality; Account management |
| Location - Precise location | COLLECTED | Booking destination coordinates and post-acceptance worker tracking | App functionality; Security/safety |
| Location - Approximate location | VERIFY | Worker discovery uses coarser location; verify exact off-device collection path | App functionality |
| Messages - Other in-app messages | COLLECTED | Booking-scoped chat | App functionality; Safety/support |
| Photos and videos - Photos | COLLECTED FOR WORKER VERIFICATION | Profile photo, CNIC image, verification selfie; optional booking-photo path must be re-checked in release build | App functionality; Account management; Security |
| Other user-generated content | COLLECTED | Booking descriptions, reviews, complaint text, support/safety records | App functionality; Safety/support |
| Device or other IDs | COLLECTED | Device push token / app-device identifiers | App functionality; Developer communications; Security |
| App activity - App interactions | VERIFY | Current Phase 4B source audit found no active analytics integration | Only declare if release build/SDK transmits it |
| App info/performance - Crash logs/Diagnostics | VERIFY | Current Phase 4B source audit found no Crashlytics; platform/provider diagnostics must still be checked | Analytics / App functionality if collected |
| Financial info - Purchase history | VERIFY | Servly stores booking/service history and transaction-related operational records; confirm final Play interpretation for the release build | App functionality |
| Files and docs | VERIFY/LIKELY NO SEPARATE CATEGORY | CNIC is currently an image; do not double-declare as file/doc unless release flow treats it as a document/file data type | Security / Account management |
| Email address | VERIFY/LIKELY NO | Current user model has email capability but current Servly auth/product flow is phone-based; confirm release build does not collect email | Account management if enabled |
| Advertising data | NO BASED ON CURRENT AUDIT | No AdMob/Google Mobile Ads/advertising found in Phase 4B source inventory | Re-check before submission |

## Sharing

Do **not** answer the Play "shared" questions only from the privacy-policy word "shared." Play has its own definitions and exceptions for service providers. For each provider (Firebase, Supabase, mapping/geocoding, push services), classify the transfer using the current Google Play definition at submission time.

## Security / deletion

- Encryption in transit: verify all release network paths before selecting the Play answer.
- Account deletion: Servly has in-app + external paths.
- External deletion URL: public, but the Play Console field is still pending.
- Real controlled deletion E2E: deferred by user; do not claim it has been production-validated.
- Retained records: disclose justified minimization/retention consistently with the Privacy Policy.

## Final checks before Play submission

1. Re-audit AndroidManifest permissions.
2. Re-audit `pubspec.lock` and Android transitive SDKs.
3. Re-run searches for analytics, ads, crash reporting and device identifiers.
4. Verify actual media upload behavior.
5. Verify exact background/foreground location behavior.
6. Run controlled real account-deletion E2E when the deferred gate is resumed.
7. Create official Servly email and align all public/in-app legal/support pages.
8. Enter deletion URL + privacy policy in Play Console.
9. Complete target audience/content and content-rating declarations.
10. Submit Data safety answers only after all items above are reconciled.
