import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

function read(rel) {
  return fs.readFileSync(path.join(root, rel), 'utf8');
}

const pubspec = read('pubspec.yaml');
const lock = read('pubspec.lock');
const manifest = read('android/app/src/main/AndroidManifest.xml');
const plist = read('ios/Runner/Info.plist');

assert.doesNotMatch(pubspec, /^\s*firebase_analytics\s*:/m);
console.log('PASS 1: firebase_analytics is removed from direct dependencies');

assert.doesNotMatch(lock, /^\s*firebase_analytics\s*:/m);
assert.doesNotMatch(lock, /^\s*firebase_analytics_platform_interface\s*:/m);
assert.doesNotMatch(lock, /^\s*firebase_analytics_web\s*:/m);
console.log('PASS 2: flutter pub get removed Firebase Analytics packages from pubspec.lock');

assert.match(plist, /<key>NSLocationWhenInUseUsageDescription<\/key>\s*<string>[^<]+<\/string>/);
console.log('PASS 3: iOS foreground location purpose string is present and non-empty');

assert.match(plist, /<key>NSCameraUsageDescription<\/key>\s*<string>[^<]+<\/string>/);
console.log('PASS 4: iOS camera purpose string is present and non-empty');

assert.match(plist, /<key>NSPhotoLibraryUsageDescription<\/key>\s*<string>[^<]+<\/string>/);
console.log('PASS 5: iOS photo-library purpose string is present and non-empty');

assert.match(
  plist,
  /<key>NSLocationAlwaysAndWhenInUseUsageDescription<\/key>\s*<string>[^<]+<\/string>/,
);
assert.doesNotMatch(plist, /NSLocationAlwaysUsageDescription/);
assert.match(plist, /<key>UIBackgroundModes<\/key>\s*<array>[\s\S]*?<string>location<\/string>[\s\S]*?<\/array>/);
console.log('PASS 6: iOS declares journey background location with a non-empty purpose');

assert.match(manifest, /android\.permission\.ACCESS_FINE_LOCATION/);
assert.match(manifest, /android\.permission\.ACCESS_COARSE_LOCATION/);
assert.match(manifest, /android\.permission\.ACCESS_BACKGROUND_LOCATION/);
assert.match(manifest, /android\.permission\.FOREGROUND_SERVICE/);
assert.match(manifest, /android\.permission\.FOREGROUND_SERVICE_LOCATION/);
console.log('PASS 7: Android declares journey background and location foreground-service permissions');

const dartFiles = [];
function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walk(full);
    } else if (entry.isFile() && full.endsWith('.dart')) {
      dartFiles.push(full);
    }
  }
}
walk(path.join(root, 'lib'));

const analyticsReferences = dartFiles.filter((full) => {
  const text = fs.readFileSync(full, 'utf8');
  return /FirebaseAnalytics|firebase_analytics|logEvent\s*\(|setAnalyticsCollectionEnabled\s*\(/.test(text);
});
assert.deepEqual(analyticsReferences, []);
console.log('PASS 8: no explicit Analytics API/source references exist under lib');

const locationText = plist.match(
  /<key>NSLocationWhenInUseUsageDescription<\/key>\s*<string>([^<]+)<\/string>/,
)?.[1] ?? '';
assert.match(locationText, /location/i);
assert.match(locationText, /service|worker|booking/i);
console.log('PASS 9: location purpose string describes a real Servly service function');

const cameraText = plist.match(
  /<key>NSCameraUsageDescription<\/key>\s*<string>([^<]+)<\/string>/,
)?.[1] ?? '';
const photoText = plist.match(
  /<key>NSPhotoLibraryUsageDescription<\/key>\s*<string>([^<]+)<\/string>/,
)?.[1] ?? '';
assert.match(cameraText, /photo|verification|profile/i);
assert.match(photoText, /photo|verification|profile/i);
console.log('PASS 10: camera/photo purpose strings describe real user-selected photo functions');

console.log('');
console.log('PHASE 4B-B9-B STATIC PLATFORM PRIVACY FIX CONTRACT: 10/10 PASSED');
