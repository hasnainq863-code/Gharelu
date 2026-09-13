# Servly iOS Mac/Xcode handoff

Prepared on Windows: 2026-08-22 (Asia/Karachi)  
Status: source/config audited; no Xcode archive, signing, APNs, device, or App Store proof

## Current source state

- The project uses Flutter Swift Package Manager integration: `FlutterGeneratedPluginSwiftPackage` is a Runner dependency/framework and the shared scheme contains the Flutter preparation pre-action. A missing Podfile is therefore not itself a defect; no Podfile was added.
- `AppDelegate` uses `FlutterImplicitEngineDelegate` and registers generated plugins.
- `Info.plist` contains foreground location, camera, and photo-library usage descriptions. It does not request background location.
- Firebase method swizzling is not explicitly disabled.
- Runner bundle identifier is still `com.example.servly`, matching the iOS entry in generated Firebase options. This is a placeholder-looking identifier and must not be guessed or changed without the owner, Apple team, and Firebase app registration.
- `GoogleService-Info.plist`, a Runner entitlements file/push capability, and an app-level `PrivacyInfo.xcprivacy` are absent.

## Required Mac/account decisions and actions

1. Choose and approve the final iOS bundle identifier. Register it in the Apple Developer account and Firebase, then update Runner/RunnerTests identifiers consistently.
2. Run FlutterFire configuration for that exact iOS app or add the downloaded `GoogleService-Info.plist` to the Runner target. Never copy configuration from a differently identified app.
3. In Xcode, enable Push Notifications and Background Modes for Background fetch and Remote notifications. Let Xcode/provisioning create the correct `aps-environment` entitlement; do not hard-code an environment on Windows.
4. Create/select the APNs authentication key and upload it to the matching Firebase iOS app with the correct key ID and Apple team ID.
5. Resolve signing team, certificates, provisioning profiles, version/build number, minimum iOS target, and Release scheme settings.
6. Build and archive on the supported current macOS/Xcode toolchain. Inspect the archive's entitlements, embedded `GoogleService-Info.plist`, plugin packages, privacy manifests, and signing identity.
7. Generate Xcode's privacy report. Add an app `PrivacyInfo.xcprivacy` only with accurate collected-data and required-reason declarations for app-owned code. Do not invent reasons or duplicate third-party SDK declarations without archive evidence.
8. Test notification permission, APNs token availability, FCM token lifecycle/refresh, foreground/background/terminated push, tap deep links, phone auth/OTP/password recovery, photo/camera permissions, foreground location/tracking, and permission denial/retry on physical iPhones.
9. Reconcile App Store privacy answers with `docs/legal/store_submission/apple_app_privacy_draft.md` using actual production collection/retention behavior.

Apple rejects required-reason API use that lacks an accurate bundled manifest. The Windows source scan cannot prove which required-reason APIs appear in the final linked archive, so archive privacy-report inspection is a release requirement rather than a guessed source patch.

Primary guidance:

- Flutter SwiftPM integration: https://docs.flutter.dev/packages-and-plugins/swift-package-manager/for-app-developers
- Firebase Messaging for Flutter/iOS: https://firebase.google.com/docs/cloud-messaging/flutter/get-started
- Apple privacy manifests: https://developer.apple.com/documentation/bundleresources/privacy-manifest-files
- Apple required-reason APIs: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api