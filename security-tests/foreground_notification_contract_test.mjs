import fs from 'node:fs';
import assert from 'node:assert/strict';

const read = (path) => fs.readFileSync(path, 'utf8');

const pubspec = read('pubspec.yaml');
const manifest = read('android/app/src/main/AndroidManifest.xml');
const coordinator = read(
  'lib/features/notifications/presentation/controllers/notification_coordinator.dart',
);

const localServicePath =
  'lib/features/notifications/data/services/local_notification_service.dart';

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  /flutter_local_notifications\s*:/.test(pubspec),
  'flutter_local_notifications dependency exists',
);

check(
  /android\.permission\.POST_NOTIFICATIONS/.test(manifest),
  'Android notification permission is explicitly declared',
);

check(
  /com\.google\.firebase\.messaging\.default_notification_channel_id/.test(manifest),
  'Firebase default notification channel metadata exists',
);

check(
  /gharelu_high_importance/.test(manifest),
  'Firebase default channel points to the Gharelu high-importance channel',
);

check(
  fs.existsSync(localServicePath),
  'foreground native notification service exists',
);

if (fs.existsSync(localServicePath)) {
  const localService = read(localServicePath);

  check(
    /gharelu_high_importance/.test(localService),
    'local notification service owns the Gharelu high-importance channel',
  );

  check(
    /Importance\.high/.test(localService),
    'foreground notification channel uses high importance',
  );

  check(
    /createNotificationChannel/.test(localService),
    'Android notification channel is explicitly created',
  );

  check(
    /\.show\s*\(/.test(localService),
    'foreground FCM messages are presented as native notifications',
  );

  check(
    /onDidReceiveNotificationResponse/.test(localService),
    'native notification taps are captured',
  );
}

check(
  !/_pushService\.foregroundMessages\.listen\(\s*_handleForegroundMessage[\s\S]*?showSnackBar/.test(
    coordinator,
  ),
  'foreground push is no longer implemented as Snackbar-only presentation',
);

check(
  /openedMessages\.listen\(_openMessage\)/.test(coordinator),
  'existing Firebase background notification tap routing is preserved',
);

check(
  /getInitialMessage\(\)/.test(coordinator),
  'terminated-app Firebase notification routing is preserved',
);

check(
  /NotificationRouteResolver\.resolve/.test(coordinator),
  'existing Gharelu notification route resolver remains authoritative',
);

console.log(
  `\nFOREGROUND NOTIFICATION CONTRACT: ${passed} checks passed.`,
);
