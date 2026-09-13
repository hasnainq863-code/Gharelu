# Servly Phase 4B-B9-A - Platform Permission & SDK Privacy Audit

Status: **VERIFY_REQUIRED**
Generated: 2026-08-30T23:28:51.034Z

- FAIL: 0
- WARN: 0
- VERIFY: 4
- PASS: 10
- INFO: 3

## Findings

### PASS - SDK_ANALYTICS_DEPENDENCY_ABSENT

firebase_analytics is not a direct pubspec dependency.

### PASS - ANALYTICS_SOURCE_USAGE_NOT_FOUND

No explicit FirebaseAnalytics/logEvent source use was found under lib/.

### PASS - CRASHLYTICS_NOT_FOUND

No firebase_crashlytics dependency or source use was found.

### PASS - ADS_SDK_NOT_FOUND

No google_mobile_ads dependency or common mobile ads source use was found.

### INFO - ANDROID_SOURCE_PERMISSIONS

Permissions explicitly present in the app main manifest. Final merged release manifest must still be checked because plugins can contribute permissions.

Evidence:
```json
[
  "android.permission.INTERNET",
  "android.permission.ACCESS_FINE_LOCATION",
  "android.permission.ACCESS_COARSE_LOCATION",
  "android.permission.ACCESS_BACKGROUND_LOCATION",
  "android.permission.FOREGROUND_SERVICE",
  "android.permission.FOREGROUND_SERVICE_LOCATION"
]
```

### PASS - ANDROID_FOREGROUND_LOCATION_PRESENT

Fine and coarse foreground location permissions are declared in the app manifest.

### PASS - ANDROID_BACKGROUND_LOCATION_PRESENT

Journey-only background location and both location foreground-service permissions are declared.

### PASS - IOS_LOCATION_USAGE_DESCRIPTION_PRESENT

NSLocationWhenInUseUsageDescription is present.

### PASS - IOS_JOURNEY_BACKGROUND_LOCATION_PRESENT

The accepted-journey background location purpose and mode are declared.

### PASS - IOS_CAMERA_USAGE_DESCRIPTION_PRESENT

NSCameraUsageDescription is present.

### PASS - IOS_PHOTO_USAGE_DESCRIPTION_PRESENT

NSPhotoLibraryUsageDescription is present.

### VERIFY - IOS_APP_PRIVACY_MANIFEST_NOT_FOUND

No app-level ios/Runner/PrivacyInfo.xcprivacy was found. This is not automatically a violation; required-reason API use by app code and third-party SDK manifests must be checked in the final archive.

### INFO - FCM_PRESENT

firebase_messaging is a direct dependency. Verify Android merged POST_NOTIFICATIONS behavior and iOS APNs/Firebase configuration in the release build.

Evidence:
```json
[
  "lib\\main.dart",
  "lib\\features\\worker\\data\\services\\worker_presence_publisher.dart",
  "lib\\features\\tracking\\data\\services\\worker_location_publisher.dart",
  "lib\\features\\notifications\\presentation\\controllers\\notification_coordinator.dart",
  "lib\\features\\notifications\\data\\services\\push_notification_service.dart",
  "lib\\features\\booking\\data\\services\\booking_location_service.dart"
]
```

### VERIFY - IOS_FIREBASE_PLIST_NOT_FOUND

GoogleService-Info.plist is not present. Generated FirebaseOptions can initialize Firebase, but iOS Firebase Messaging/APNs release configuration still needs explicit verification.

### VERIFY - IOS_PODFILE_NOT_FOUND

No ios/Podfile was found. iOS plugin build/privacy-manifest verification cannot be considered complete.

### VERIFY - IOS_PODFILE_LOCK_NOT_FOUND

ios/Podfile.lock is absent; final iOS third-party SDK/privacy-manifest inventory must be performed after pods are resolved on macOS.

### INFO - PRIVACY_RELEVANT_DIRECT_DEPENDENCIES

Privacy-relevant direct Flutter dependencies detected.

Evidence:
```json
[
  "firebase_core",
  "firebase_auth",
  "cloud_firestore",
  "firebase_storage",
  "firebase_messaging",
  "google_maps_flutter",
  "geolocator",
  "geocoding",
  "image_picker",
  "permission_handler",
  "supabase_flutter"
]
```

## Deliberately not claimed

- Final merged Android release manifest has not been inspected by this static audit.
- Final iOS archive privacy manifests / SDK signatures have not been inspected.
- Google Play Console has not been updated.
- App Store Connect has not been updated.
- Controlled production deletion E2E remains deferred.
