# Apple App Privacy Draft - Servly

Status: **DRAFT - NOT SUBMITTED**
Prepared: 20 August 2026

Apple App Privacy answers must describe data collected by Servly **and integrated third-party partners**. Re-check the exact iOS release build and SDK privacy manifests before submission.

## Required Privacy Policy URL

https://servly-c4e80.web.app/privacy

Status: public and verified; **not yet entered in App Store Connect**.

## Optional Privacy Choices URL candidate

https://servly-c4e80.web.app/delete-account

Apple describes Privacy Choices as an optional public resource for managing privacy choices such as access/deletion. This URL can be considered for that field, but it is not being entered automatically by B8.

## Draft Apple data-type mapping

| Apple data type | Draft state | Servly evidence/use | Linked to user? draft |
|---|---|---|---|
| Contact Info - Name | LIKELY COLLECTED | Profile identity | Likely Yes |
| Contact Info - Phone Number | COLLECTED | Account/authentication | Yes |
| Contact Info - Physical Address | COLLECTED | Profile and booking/service address | Yes |
| Contact Info - Email Address | VERIFY/LIKELY NO | Phone-first product; confirm release build | If collected, likely Yes |
| Location - Precise Location | COLLECTED | Booking destination and active worker tracking | Yes in operational context |
| Location - Coarse Location | VERIFY | Worker discovery uses coarser location; confirm collection/transmission path | Likely Yes if retained with account/worker |
| User Content - Emails or Text Messages | COLLECTED | Apple explicitly includes non-SMS private in-app messages in this category | Yes |
| User Content - Photos or Videos | COLLECTED FOR WORKER VERIFICATION | Profile photo, CNIC image, verification selfie; verify optional booking-photo behavior | Yes |
| User Content - Customer Support | COLLECTED | Complaints/support-related user submissions | Yes |
| User Content - Other User Content | COLLECTED | Booking descriptions, reviews and free-form complaint text | Yes |
| Identifiers - User ID | COLLECTED | Account/internal identifiers | Yes |
| Identifiers - Device ID | VERIFY/COLLECTED-LIKE | Push/device identifiers; map exact Apple taxonomy to SDK behavior | Likely Yes if associated |
| Purchases - Purchase History | VERIFY | Booking/service transaction history exists; confirm final Apple interpretation | Likely Yes if declared |
| Usage Data - Product Interaction | VERIFY | No active FirebaseAnalytics found in current source audit | Depends on release SDKs |
| Diagnostics - Crash/Performance | VERIFY | No Crashlytics found in current source audit; check Apple/Firebase/Supabase SDK behavior | Depends on release SDKs |
| Sensitive Info | VERIFY CAREFULLY | CNIC/selfie are identity-verification material; Apple Sensitive Info examples include biometric data, but an ordinary verification selfie is not automatically biometric processing. Do not mark biometric use unless the release system actually performs biometric identification/analysis. | Depends on implementation |
| Advertising Data | NO BASED ON CURRENT AUDIT | No advertising integration found | No |

## Draft purposes

Likely purposes to map per data type:
- App Functionality
- Account Management
- Fraud Prevention / Security
- Customer Support

Use Analytics only if the release build actually collects analytics/diagnostic data that fits Apple's definition. Do not select Third-Party Advertising, Developer Advertising/Marketing, or Tracking unless the release build actually performs those activities.

## Account deletion review gate

Apple requires account-creating apps to let users initiate deletion in-app.

Servly currently has an in-app deletion request route and aligned deletion processor. However:
- the real controlled production deletion E2E remains deferred;
- official contact email remains TBD;
- do not claim full production deletion validation until the deferred test is run.

## Age-rating questionnaire draft

- Messaging and Chat: **Yes**
- User-Generated Content: **Likely Yes / verify final review visibility**
- Social Media: **No based on current V1**
- Advertising: **No based on current Phase 4B audit**
- Gambling: **No**
- Contests: **No**

App Store Connect should calculate the rating from the final questionnaire.

## Final checks before App Store submission

1. Inspect all iOS SDK privacy manifests in the final archive.
2. Confirm iOS permission purpose strings match actual location/camera/photo behavior.
3. Confirm whether booking photos are truly uploaded/retained in the release build.
4. Re-audit analytics/crash/ad SDKs.
5. Run the deferred controlled real deletion E2E.
6. Create official Servly email and align all legal/support pages.
7. Enter the public Privacy Policy URL in App Store Connect.
8. Complete App Privacy details for all collected data and partner SDKs.
9. Complete age rating.
10. Submit only after the disclosures match the actual release build.
