# Servly Phase 4B-B8 - Store Privacy & Submission Alignment

Prepared: 20 August 2026

## Purpose

This package prepares the Google Play and Apple App Store privacy/submission disclosures from Servly's validated Phase 4B data inventory. It does **not** submit anything to Google Play Console or App Store Connect.

## Public URLs already available

- Privacy Policy: https://servly-c4e80.web.app/privacy
- External account deletion: https://servly-c4e80.web.app/delete-account

These URLs are already publicly live. The Play Console and App Store Connect metadata fields have not yet been filled in.

## Current non-negotiable blockers / deferred gates

1. Official Servly support/legal/privacy email: **TBD**
2. Controlled real account deletion E2E: **deferred by user**
3. Google Play Data safety form: **not submitted**
4. Google Play external deletion URL field: **not entered**
5. Google Play target audience/content declaration: **not finalized**
6. Google Play content rating questionnaire: **not completed**
7. App Store Connect Privacy Policy URL: **not entered**
8. App Store privacy nutrition details: **not submitted**
9. Apple age-rating questionnaire: **not completed**
10. Terms, Support and Community Standards public pages: **hold until official email alignment**

## Current product/data facts used for the draft

Strongly supported by the current Servly privacy/data inventory:

- Account identifier and phone-based authentication
- Name/profile information
- Customer/worker physical address information
- Customer booking destination coordinates
- Worker discovery location and post-acceptance precise tracking location
- Worker profile photo
- Worker CNIC image and verification selfie
- Service category, booking type, descriptions, booking status/history and operational records
- In-app booking messages
- Ratings, reviews and complaints
- Notification preferences and device push-notification tokens
- Authentication/network/error/security records where generated
- Firebase / Supabase / mapping-geocoding service providers

The Phase 4B source audit found **no active FirebaseAnalytics, Crashlytics, AdMob, Google Mobile Ads or advertising integration**. Re-run that inventory immediately before store submission because dependencies and code can change.

## Google Play gates

### Account deletion

Servly currently has:
- an in-app deletion request path;
- a public external deletion resource;
- a backend processor and deletion/minimization behavior;
- disclosed retained/minimized records.

Still required before declaring production validation complete:
- run the deferred controlled real-account E2E;
- enter the external deletion URL in Play Console;
- keep the policy synchronized with deployed behavior.

### Data safety

Use `google_play_data_safety_draft.md` as a draft only. Every entry must be re-checked against:
- the exact release build;
- all SDKs included in that build;
- what those SDKs transmit and retain;
- whether data is collected, shared, optional, required, encrypted in transit, or user-deletable.

### Target audience

Do not select child age groups merely because household services may benefit people of any age. Google says selected age groups represent the audience the app is designed for, and choosing a child age group triggers Families-policy requirements.

Current Servly legal copy says a minor/person lacking legal capacity must not independently enter a binding service transaction and a parent/legal guardian should create, supervise or authorize where required.

Therefore B8 status remains **DECISION REQUIRED**. Do not mark Families compliance or a child-directed audience without a deliberate product/store decision.

## Apple gates

### Privacy Policy URL

Use:
https://servly-c4e80.web.app/privacy

Status: public and verified, but **not yet entered in App Store Connect**.

### Account deletion

The app has an in-app account deletion path. Apple requires account-creating apps to allow initiation of account deletion in the app. The current Servly implementation is aligned in design, but the controlled real-account production E2E remains deferred and must not be claimed as validated.

### App Privacy

Use `apple_app_privacy_draft.md` as a draft. Apple requires disclosures to include data collected by the app and integrated third-party partners.

### Age rating

At minimum, re-check the Apple age-rating questionnaire against:
- Messaging and Chat: **Yes** (Servly has booking-scoped private chat)
- User-Generated Content: **Likely Yes / verify presentation scope** (reviews/comments and complaint/user text exist; worker reviews may be visible to customers)
- Social Media: **No based on current V1** (no social feed/reposting/follow graph)
- Advertising: **No based on current Phase 4B source audit**
- Gambling: **No**
- Contests: **No**

Let App Store Connect calculate the resulting age rating; do not invent one manually.

## Release-time rule

If code, SDKs, tracking behavior, authentication, analytics, advertising, payment handling, media upload behavior, or retention changes before submission, repeat the data inventory and update both stores before release.
