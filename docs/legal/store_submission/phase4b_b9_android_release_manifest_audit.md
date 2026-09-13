# Servly Phase 4B-B9-C - Android Release Manifest & Notification Audit

Status: **ANDROID_RELEASE_STATIC_CLEAN**
Generated: 2026-08-30T23:28:49.428Z

Selected manifest: `build\app\intermediates\packaged_manifests\release\processReleaseManifestForPackage\AndroidManifest.xml`

## Final merged permissions

- android.permission.ACCESS_BACKGROUND_LOCATION
- android.permission.ACCESS_COARSE_LOCATION
- android.permission.ACCESS_FINE_LOCATION
- android.permission.ACCESS_NETWORK_STATE
- android.permission.ACCESS_WIFI_STATE
- android.permission.FOREGROUND_SERVICE
- android.permission.FOREGROUND_SERVICE_LOCATION
- android.permission.INTERNET
- android.permission.POST_NOTIFICATIONS
- android.permission.WAKE_LOCK
- com.google.android.c2dm.permission.RECEIVE
- com.google.android.providers.gsf.permission.READ_GSERVICES
- com.systems.servly.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION

## Findings

### INFO - MERGED_RELEASE_MANIFEST

Merged/packaged release manifest selected for audit.

```json
"build\\app\\intermediates\\packaged_manifests\\release\\processReleaseManifestForPackage\\AndroidManifest.xml"
```

### INFO - MERGED_RELEASE_PERMISSIONS

Final release permissions after manifest merging.

```json
[
  "android.permission.ACCESS_BACKGROUND_LOCATION",
  "android.permission.ACCESS_COARSE_LOCATION",
  "android.permission.ACCESS_FINE_LOCATION",
  "android.permission.ACCESS_NETWORK_STATE",
  "android.permission.ACCESS_WIFI_STATE",
  "android.permission.FOREGROUND_SERVICE",
  "android.permission.FOREGROUND_SERVICE_LOCATION",
  "android.permission.INTERNET",
  "android.permission.POST_NOTIFICATIONS",
  "android.permission.WAKE_LOCK",
  "com.google.android.c2dm.permission.RECEIVE",
  "com.google.android.providers.gsf.permission.READ_GSERVICES",
  "com.systems.servly.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
]
```

### PASS - POST_NOTIFICATIONS_PRESENT

POST_NOTIFICATIONS is present in the merged release manifest.

### PASS - FOREGROUND_LOCATION_PRESENT

Fine and coarse foreground location permissions are present in the merged release manifest.

### PASS - BACKGROUND_LOCATION_PRESENT

Background location is present for accepted worker journeys.

### PASS - LOCATION_FOREGROUND_SERVICE_PRESENT

Location foreground-service permissions are present for journey continuity.

### PASS - LEGACY_STORAGE_ABSENT

No legacy READ/WRITE_EXTERNAL_STORAGE permission is present.

### PASS - ANDROID_MEDIA_PERMISSION_ABSENT

No READ_MEDIA_* permission is present in the merged release manifest.

### INFO - ANDROID_CAMERA_PERMISSION_ABSENT

CAMERA is not in the merged release manifest. This can be valid for intent/system-picker based capture; physical camera flow still needs testing.

### PASS - INTERNET_PRESENT

INTERNET permission is present.

### INFO - TARGET_SDK

Merged manifest targetSdkVersion=36.

### PASS - TARGET_SDK_NOTIFICATION_MODEL

Target SDK is Android 13+ so runtime POST_NOTIFICATIONS handling is applicable.

### INFO - MANIFEST_MERGER_BLAME_REPORT

Manifest merger blame/provenance report found.

```json
"build\\app\\intermediates\\manifest_merge_blame_file\\release\\processReleaseMainManifest\\manifest-merger-blame-release-report.txt"
```

### INFO - POST_NOTIFICATIONS_PROVENANCE

Manifest merger report contains POST_NOTIFICATIONS provenance.

```json
[
  "33-->[:firebase_messaging] F:\\servly\\build\\firebase_messaging\\intermediates\\merged_manifest\\release\\processReleaseManifest\\AndroidManifest.xml:9:5-79\n33-->[:firebase_messaging] F:\\servly\\build\\firebase_messaging\\intermediates\\merged_manifest\\release\\processReleaseManifest\\AndroidManifest.xml:9:22-76\n34    <uses-permission android:name=\"android.permission.POST_NOTIFICATIONS\" />\n34-->[:firebase_messaging] F:\\servly\\build\\firebase_messaging\\intermediates\\merged_manifest\\release\\processReleaseManifest\\AndroidManifest.xml:11:5-77\n34-->[:firebase_messaging] F:\\servly\\build\\firebase_messaging\\intermediates\\merged_manifest\\release\\processReleaseManifest\\AndroidManifest.xml:11:22-74\n35"
]
```

## Deliberately not claimed

- Physical Android notification-permission prompt tested: NO
- Real FCM push delivery tested on release build: NO
- Google Play Console updated: NO
