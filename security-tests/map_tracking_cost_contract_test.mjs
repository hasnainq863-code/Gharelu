import assert from 'node:assert/strict';
import fs from 'node:fs';

function read(relativePath) {
  return fs
    .readFileSync(new URL(relativePath, import.meta.url), 'utf8')
    .replace(/\r\n/g, '\n');
}

const publisherPolicy = read(
  '../lib/features/tracking/domain/publishing/location_publish_policy.dart',
);
const routePolicy = read(
  '../lib/features/tracking/domain/routing/route_refresh_policy.dart',
);
const interpolation = read(
  '../lib/features/tracking/domain/presentation/tracking_interpolation.dart',
);
const mapWidgets = read(
  '../lib/features/booking/presentation/widgets/discovery_maps.dart',
);
const customerScreen = read(
  '../lib/features/tracking/presentation/screens/customer_tracking_screen.dart',
);
const workerScreen = read(
  '../lib/features/worker/presentation/screens/worker_active_job_screen.dart',
);
const androidManifest = read('../android/app/src/main/AndroidManifest.xml');
const iosPlist = read('../ios/Runner/Info.plist');

let passed = 0;
function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  /travellingInterval = Duration\(seconds: 9\)/.test(publisherPolicy) &&
    /stationaryHeartbeat = Duration\(seconds: 30\)/.test(publisherPolicy),
  'precise writes are bounded near ten seconds with a stationary heartbeat',
);
check(
  /minimumInterval = Duration\(seconds: 25\)/.test(routePolicy) &&
    /stationaryRefreshInterval = Duration\(seconds: 90\)/.test(routePolicy),
  'route refreshes use one conservative centralized cadence',
);
check(
  !interpolation.includes('Supabase') &&
    !interpolation.includes('Firebase') &&
    !interpolation.includes('updateWorkerLocation'),
  'marker interpolation is client-only and cannot create backend writes',
);

const scheduledStart = mapWidgets.indexOf('class ScheduledSearchRadiusMap');
const scheduledSource = mapWidgets.slice(scheduledStart);
check(
  scheduledStart >= 0 &&
    !scheduledSource.includes("data?['workerId']") &&
    !scheduledSource.includes("MarkerId('worker')"),
  'scheduled availability never exposes worker identifiers or precise pins',
);
check(
  /bool get _shouldListenTracking =>[\s\S]*workerArriving/.test(
    customerScreen,
  ) &&
    !/bool get _shouldListenTracking =>[\s\S]{0,100}arrived/.test(
      customerScreen,
    ),
  'customers subscribe to precise tracking only while the worker is arriving',
);

const workerGate = workerScreen.slice(
  workerScreen.indexOf('bool get _shouldPublishTracking'),
  workerScreen.indexOf('bool get _isTradeService'),
);
check(
  workerGate.includes('workerArriving') &&
    !workerGate.includes('BookingStatus.arrived') &&
    !workerGate.includes('BookingStatus.inProgress'),
  'workers publish precise tracking only during the journey',
);
check(
  /nextStatus == BookingStatus\.arrived[\s\S]*stopWorkerTracking/.test(
    workerScreen,
  ),
  'the arrival transition explicitly stops precise tracking',
);
check(
  androidManifest.includes('ACCESS_BACKGROUND_LOCATION') &&
    androidManifest.includes('FOREGROUND_SERVICE_LOCATION'),
  'Android declares journey background and foreground-service permissions',
);
check(
  iosPlist.includes('NSLocationAlwaysAndWhenInUseUsageDescription') &&
    iosPlist.includes('<string>location</string>'),
  'iOS declares journey-only always-location rationale and background mode',
);
check(
  !customerScreen.includes('estimatedArrivalMinutes') &&
    !customerScreen.includes('min away'),
  'customer journey UI contains no fixed or fabricated ETA',
);

console.log('');
console.log(`MAP/TRACKING COST CONTRACT: ${passed}/10 PASSED`);
