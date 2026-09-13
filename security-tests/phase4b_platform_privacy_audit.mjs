import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();

function exists(rel) {
  return fs.existsSync(path.join(root, rel));
}

function read(rel) {
  const full = path.join(root, rel);
  return fs.existsSync(full) ? fs.readFileSync(full, 'utf8') : '';
}

function has(text, pattern) {
  return pattern instanceof RegExp ? pattern.test(text) : text.includes(pattern);
}

function walk(dirRel, predicate = () => true) {
  const start = path.join(root, dirRel);
  const files = [];
  if (!fs.existsSync(start)) return files;
  const stack = [start];
  while (stack.length) {
    const current = stack.pop();
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) {
        if (
          entry.name === '.dart_tool' ||
          entry.name === 'build' ||
          entry.name === '.git' ||
          entry.name === 'node_modules'
        ) {
          continue;
        }
        stack.push(full);
      } else if (predicate(full)) {
        files.push(full);
      }
    }
  }
  return files;
}

function searchLib(regex) {
  const matches = [];
  for (const full of walk('lib', (p) => p.endsWith('.dart'))) {
    const text = fs.readFileSync(full, 'utf8');
    if (regex.test(text)) {
      matches.push(path.relative(root, full));
    }
    regex.lastIndex = 0;
  }
  return matches;
}

const findings = [];
function finding(level, id, message, evidence = null) {
  findings.push({ level, id, message, evidence });
}

const pubspec = read('pubspec.yaml');
const lock = read('pubspec.lock');
const androidManifest = read('android/app/src/main/AndroidManifest.xml');
const infoPlist = read('ios/Runner/Info.plist');
const podfile = read('ios/Podfile');
const podfileLock = read('ios/Podfile.lock');

const deps = {
  firebaseAnalytics: /^\s*firebase_analytics\s*:/m.test(pubspec),
  firebaseCrashlytics: /^\s*firebase_crashlytics\s*:/m.test(pubspec),
  googleMobileAds: /^\s*google_mobile_ads\s*:/m.test(pubspec),
  geolocator: /^\s*geolocator\s*:/m.test(pubspec),
  imagePicker: /^\s*image_picker\s*:/m.test(pubspec),
  permissionHandler: /^\s*permission_handler\s*:/m.test(pubspec),
  firebaseMessaging: /^\s*firebase_messaging\s*:/m.test(pubspec),
  googleMaps: /^\s*google_maps_flutter\s*:/m.test(pubspec),
  firebaseStorage: /^\s*firebase_storage\s*:/m.test(pubspec),
  supabase: /^\s*supabase_flutter\s*:/m.test(pubspec),
};

const analyticsUsage = searchLib(
  /FirebaseAnalytics|firebase_analytics|logEvent\s*\(|setAnalyticsCollectionEnabled\s*\(/,
);
const crashlyticsUsage = searchLib(/FirebaseCrashlytics|firebase_crashlytics/);
const adsUsage = searchLib(/google_mobile_ads|MobileAds|AdWidget|BannerAd|InterstitialAd/);
const geolocatorUsage = searchLib(/Geolocator|geolocator/);
const imagePickerUsage = searchLib(/ImagePicker|ImageSource\.(camera|gallery)|image_picker/);
const messagingUsage = searchLib(/FirebaseMessaging|firebase_messaging|requestPermission\s*\(/);

if (deps.firebaseAnalytics) {
  finding(
    'WARN',
    'SDK_ANALYTICS_DEPENDENCY_PRESENT',
    'firebase_analytics is a direct dependency. No final store declaration should say analytics is absent until SDK collection is intentionally disabled or the package is removed/verified.',
    analyticsUsage.length ? analyticsUsage : 'No explicit analytics API use found in lib/',
  );
} else {
  finding(
    'PASS',
    'SDK_ANALYTICS_DEPENDENCY_ABSENT',
    'firebase_analytics is not a direct pubspec dependency.',
  );
}

if (analyticsUsage.length) {
  finding(
    'WARN',
    'ANALYTICS_SOURCE_USAGE_FOUND',
    'Explicit analytics-related source references were found.',
    analyticsUsage,
  );
} else {
  finding(
    'PASS',
    'ANALYTICS_SOURCE_USAGE_NOT_FOUND',
    'No explicit FirebaseAnalytics/logEvent source use was found under lib/.',
  );
}

if (deps.firebaseCrashlytics || crashlyticsUsage.length) {
  finding(
    'WARN',
    'CRASHLYTICS_PRESENT',
    'Crashlytics dependency or source usage was found and must be reflected in store disclosures.',
    crashlyticsUsage,
  );
} else {
  finding(
    'PASS',
    'CRASHLYTICS_NOT_FOUND',
    'No firebase_crashlytics dependency or source use was found.',
  );
}

if (deps.googleMobileAds || adsUsage.length) {
  finding(
    'WARN',
    'ADS_SDK_PRESENT',
    'Advertising SDK/code was found and must be reviewed before store submission.',
    adsUsage,
  );
} else {
  finding(
    'PASS',
    'ADS_SDK_NOT_FOUND',
    'No google_mobile_ads dependency or common mobile ads source use was found.',
  );
}

if (!exists('android/app/src/main/AndroidManifest.xml')) {
  finding('FAIL', 'ANDROID_MANIFEST_MISSING', 'Android main manifest is missing.');
} else {
  const androidPerms = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION',
    'android.permission.ACCESS_BACKGROUND_LOCATION',
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.FOREGROUND_SERVICE_LOCATION',
    'android.permission.CAMERA',
    'android.permission.READ_EXTERNAL_STORAGE',
    'android.permission.WRITE_EXTERNAL_STORAGE',
    'android.permission.READ_MEDIA_IMAGES',
    'android.permission.POST_NOTIFICATIONS',
  ].filter((p) => androidManifest.includes(p));

  finding(
    'INFO',
    'ANDROID_SOURCE_PERMISSIONS',
    'Permissions explicitly present in the app main manifest. Final merged release manifest must still be checked because plugins can contribute permissions.',
    androidPerms,
  );

  if (deps.geolocator || geolocatorUsage.length) {
    if (
      androidManifest.includes('android.permission.ACCESS_FINE_LOCATION') &&
      androidManifest.includes('android.permission.ACCESS_COARSE_LOCATION')
    ) {
      finding(
        'PASS',
        'ANDROID_FOREGROUND_LOCATION_PRESENT',
        'Fine and coarse foreground location permissions are declared in the app manifest.',
      );
    } else {
      finding(
        'FAIL',
        'ANDROID_FOREGROUND_LOCATION_MISSING',
        'Location code/dependency exists but fine/coarse Android foreground location permissions are incomplete.',
      );
    }
  }

  if (
    androidManifest.includes('android.permission.ACCESS_BACKGROUND_LOCATION') &&
    androidManifest.includes('android.permission.FOREGROUND_SERVICE') &&
    androidManifest.includes('android.permission.FOREGROUND_SERVICE_LOCATION')
  ) {
    finding(
      'PASS',
      'ANDROID_BACKGROUND_LOCATION_PRESENT',
      'Journey-only background location and both location foreground-service permissions are declared.',
    );
  } else {
    finding(
      'FAIL',
      'ANDROID_JOURNEY_LOCATION_PERMISSIONS_INCOMPLETE',
      'Accepted worker journeys require background location and both foreground-service permissions.',
    );
  }

  for (const legacy of [
    'android.permission.READ_EXTERNAL_STORAGE',
    'android.permission.WRITE_EXTERNAL_STORAGE',
  ]) {
    if (androidManifest.includes(legacy)) {
      finding(
        'WARN',
        'ANDROID_LEGACY_STORAGE_PERMISSION',
        `Legacy storage permission ${legacy} is declared; verify necessity for current target SDK and picker flow.`,
      );
    }
  }
}

if (!exists('ios/Runner/Info.plist')) {
  finding('FAIL', 'IOS_INFO_PLIST_MISSING', 'ios/Runner/Info.plist is missing.');
} else {
  if (deps.geolocator || geolocatorUsage.length) {
    if (infoPlist.includes('NSLocationWhenInUseUsageDescription')) {
      finding(
        'PASS',
        'IOS_LOCATION_USAGE_DESCRIPTION_PRESENT',
        'NSLocationWhenInUseUsageDescription is present.',
      );
    } else {
      finding(
        'FAIL',
        'IOS_LOCATION_USAGE_DESCRIPTION_MISSING',
        'Location code/dependency exists but NSLocationWhenInUseUsageDescription is missing.',
      );
    }

    if (
      infoPlist.includes('NSLocationAlwaysAndWhenInUseUsageDescription') &&
      /<key>UIBackgroundModes<\/key>\s*<array>[\s\S]*?<string>location<\/string>/.test(
        infoPlist,
      )
    ) {
      finding(
        'PASS',
        'IOS_JOURNEY_BACKGROUND_LOCATION_PRESENT',
        'The accepted-journey background location purpose and mode are declared.',
      );
    } else {
      finding(
        'FAIL',
        'IOS_JOURNEY_BACKGROUND_LOCATION_INCOMPLETE',
        'Accepted worker journeys require the iOS always-location purpose and location background mode.',
      );
    }
  }

  if (deps.imagePicker || imagePickerUsage.length) {
    if (infoPlist.includes('NSCameraUsageDescription')) {
      finding(
        'PASS',
        'IOS_CAMERA_USAGE_DESCRIPTION_PRESENT',
        'NSCameraUsageDescription is present.',
      );
    } else {
      finding(
        'FAIL',
        'IOS_CAMERA_USAGE_DESCRIPTION_MISSING',
        'image_picker/camera usage exists but NSCameraUsageDescription is missing.',
      );
    }

    if (infoPlist.includes('NSPhotoLibraryUsageDescription')) {
      finding(
        'PASS',
        'IOS_PHOTO_USAGE_DESCRIPTION_PRESENT',
        'NSPhotoLibraryUsageDescription is present.',
      );
    } else {
      finding(
        'FAIL',
        'IOS_PHOTO_USAGE_DESCRIPTION_MISSING',
        'image_picker/gallery usage exists but NSPhotoLibraryUsageDescription is missing.',
      );
    }
  }
}

if (exists('ios/Runner/PrivacyInfo.xcprivacy')) {
  finding(
    'PASS',
    'IOS_APP_PRIVACY_MANIFEST_PRESENT',
    'An app-level PrivacyInfo.xcprivacy file exists. Its reasons/data declarations still require semantic review.',
  );
} else {
  finding(
    'VERIFY',
    'IOS_APP_PRIVACY_MANIFEST_NOT_FOUND',
    'No app-level ios/Runner/PrivacyInfo.xcprivacy was found. This is not automatically a violation; required-reason API use by app code and third-party SDK manifests must be checked in the final archive.',
  );
}

if (deps.firebaseMessaging) {
  finding(
    'INFO',
    'FCM_PRESENT',
    'firebase_messaging is a direct dependency. Verify Android merged POST_NOTIFICATIONS behavior and iOS APNs/Firebase configuration in the release build.',
    messagingUsage,
  );
}

if (exists('ios/Runner/GoogleService-Info.plist')) {
  finding(
    'INFO',
    'IOS_FIREBASE_PLIST_PRESENT',
    'ios/Runner/GoogleService-Info.plist exists.',
  );
} else if (/^\s*firebase_core\s*:/m.test(pubspec)) {
  finding(
    'VERIFY',
    'IOS_FIREBASE_PLIST_NOT_FOUND',
    'GoogleService-Info.plist is not present. Generated FirebaseOptions can initialize Firebase, but iOS Firebase Messaging/APNs release configuration still needs explicit verification.',
  );
}

if (!exists('ios/Podfile')) {
  finding(
    'VERIFY',
    'IOS_PODFILE_NOT_FOUND',
    'No ios/Podfile was found. iOS plugin build/privacy-manifest verification cannot be considered complete.',
  );
} else {
  finding('INFO', 'IOS_PODFILE_PRESENT', 'ios/Podfile exists.');
}

if (podfileLock) {
  finding(
    'INFO',
    'IOS_PODFILE_LOCK_PRESENT',
    'ios/Podfile.lock exists, allowing installed pod versions to be reviewed.',
  );
} else {
  finding(
    'VERIFY',
    'IOS_PODFILE_LOCK_NOT_FOUND',
    'ios/Podfile.lock is absent; final iOS third-party SDK/privacy-manifest inventory must be performed after pods are resolved on macOS.',
  );
}

const directDeps = [];
for (const name of [
  'firebase_core',
  'firebase_auth',
  'cloud_firestore',
  'firebase_storage',
  'firebase_messaging',
  'firebase_analytics',
  'firebase_crashlytics',
  'google_mobile_ads',
  'google_maps_flutter',
  'geolocator',
  'geocoding',
  'image_picker',
  'permission_handler',
  'supabase_flutter',
]) {
  if (new RegExp(`^\\s*${name}\\s*:`, 'm').test(pubspec)) directDeps.push(name);
}

finding(
  'INFO',
  'PRIVACY_RELEVANT_DIRECT_DEPENDENCIES',
  'Privacy-relevant direct Flutter dependencies detected.',
  directDeps,
);

const fails = findings.filter((f) => f.level === 'FAIL');
const warns = findings.filter((f) => f.level === 'WARN');
const verifies = findings.filter((f) => f.level === 'VERIFY');

const status =
  fails.length > 0
    ? 'BLOCKED'
    : warns.length > 0 || verifies.length > 0
      ? 'VERIFY_REQUIRED'
      : 'STATIC_AUDIT_CLEAN';

const report = {
  phase: '4B-B9-A',
  title: 'Platform Permission & SDK Privacy Audit',
  auditedAt: new Date().toISOString(),
  root,
  status,
  counts: {
    fail: fails.length,
    warn: warns.length,
    verify: verifies.length,
    pass: findings.filter((f) => f.level === 'PASS').length,
    info: findings.filter((f) => f.level === 'INFO').length,
  },
  dependencies: deps,
  sourceUsage: {
    analytics: analyticsUsage,
    crashlytics: crashlyticsUsage,
    ads: adsUsage,
    geolocator: geolocatorUsage,
    imagePicker: imagePickerUsage,
    messaging: messagingUsage,
  },
  findings,
  claims: {
    releaseMergedAndroidManifestChecked: false,
    iosArchivePrivacyManifestsChecked: false,
    playConsoleUpdated: false,
    appStoreConnectUpdated: false,
    productionDeletionE2EChecked: false,
  },
};

const reportDir = path.join(
  root,
  'docs',
  'legal',
  'store_submission',
);
fs.mkdirSync(reportDir, { recursive: true });

const jsonPath = path.join(
  reportDir,
  'phase4b_b9_platform_privacy_audit.json',
);
fs.writeFileSync(jsonPath, JSON.stringify(report, null, 2), 'utf8');

const lines = [];
lines.push('# Servly Phase 4B-B9-A - Platform Permission & SDK Privacy Audit');
lines.push('');
lines.push(`Status: **${status}**`);
lines.push(`Generated: ${report.auditedAt}`);
lines.push('');
lines.push(`- FAIL: ${report.counts.fail}`);
lines.push(`- WARN: ${report.counts.warn}`);
lines.push(`- VERIFY: ${report.counts.verify}`);
lines.push(`- PASS: ${report.counts.pass}`);
lines.push(`- INFO: ${report.counts.info}`);
lines.push('');
lines.push('## Findings');
lines.push('');
for (const f of findings) {
  lines.push(`### ${f.level} - ${f.id}`);
  lines.push('');
  lines.push(f.message);
  if (f.evidence !== null) {
    lines.push('');
    lines.push('Evidence:');
    lines.push('```json');
    lines.push(JSON.stringify(f.evidence, null, 2));
    lines.push('```');
  }
  lines.push('');
}
lines.push('## Deliberately not claimed');
lines.push('');
lines.push('- Final merged Android release manifest has not been inspected by this static audit.');
lines.push('- Final iOS archive privacy manifests / SDK signatures have not been inspected.');
lines.push('- Google Play Console has not been updated.');
lines.push('- App Store Connect has not been updated.');
lines.push('- Controlled production deletion E2E remains deferred.');
lines.push('');

const mdPath = path.join(
  reportDir,
  'phase4b_b9_platform_privacy_audit.md',
);
fs.writeFileSync(mdPath, lines.join('\n'), 'utf8');

console.log('');
console.log('SERVLY PHASE 4B-B9-A PLATFORM PRIVACY AUDIT');
console.log(`STATUS: ${status}`);
console.log('');
for (const f of findings) {
  console.log(`${f.level}: ${f.id}`);
  console.log(`  ${f.message}`);
  if (Array.isArray(f.evidence) && f.evidence.length) {
    for (const item of f.evidence) console.log(`    - ${item}`);
  } else if (typeof f.evidence === 'string' && f.evidence) {
    console.log(`    ${f.evidence}`);
  }
}
console.log('');
console.log(
  `SUMMARY: FAIL=${report.counts.fail} WARN=${report.counts.warn} VERIFY=${report.counts.verify} PASS=${report.counts.pass} INFO=${report.counts.info}`,
);
console.log('');
console.log(
  'Report: docs\\legal\\store_submission\\phase4b_b9_platform_privacy_audit.md',
);
console.log(
  'JSON:   docs\\legal\\store_submission\\phase4b_b9_platform_privacy_audit.json',
);
console.log('');
console.log('NO runtime code was changed by this audit.');
console.log('NO store submission was performed.');
console.log('NO backend or production data was changed.');
