import assert from 'node:assert/strict';
import fs from 'node:fs';

function read(relativePath) {
  return fs
    .readFileSync(new URL(relativePath, import.meta.url), 'utf8')
    .replace(/\r\n/g, '\n');
}

const edge = read('../supabase/functions/journey-route/index.ts');
const authorization = read('../supabase/functions/journey-route/authorization.mjs');
const config = read('../supabase/config.toml');
const policy = read(
  '../lib/features/tracking/domain/routing/route_refresh_policy.dart',
);
const service = read(
  '../lib/features/tracking/data/services/supabase_route_service.dart',
);

let passed = 0;
function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  edge.includes("Deno.env.get('OPENROUTESERVICE_API_KEY')"),
  'route provider key is loaded only from an Edge Function secret',
);
check(
  !service.includes('OPENROUTESERVICE_API_KEY') &&
    !service.includes('api.openrouteservice.org'),
  'the Flutter client contains neither the key name nor provider endpoint',
);
check(
  /text\(booking\.status\) !== 'workerArriving'/.test(authorization),
  'journey routes are authorized only while the selected worker is travelling',
);
check(
  /const workerId = text\(booking\.selectedWorkerId\)/.test(authorization) &&
    /normalizedCallerId !== customerId && normalizedCallerId !== workerId/.test(
      authorization,
    ),
  'only the booking customer or selected worker can obtain a journey route',
);
check(
  !authorization.includes('assignmentId') &&
    !edge.includes('assignmentId'),
  'assignment-based route compatibility is absent from the booking-only authorization path',
);
check(
  /const bookingId = text\(bodyResult\.body\.bookingId\)/.test(edge) &&
    /\^\[A-Za-z0-9_-\]\{6,128\}\$/.test(edge),
  'booking identity is explicitly parsed and validated before Firestore access',
);
check(
  /firestore\.getDocument\(`bookings\/\$\{bookingId\}`\)/.test(edge) &&
    /resolveJourneyRouteAuthorization\(\{[\s\S]*bookingId,[\s\S]*booking,[\s\S]*callerId,[\s\S]*\}\)/.test(edge),
  'the route is authorized from the canonical private booking document',
);
check(
  /const windowKey = `\$\{callerId\}:\$\{bookingId\}`/.test(edge),
  'route refresh throttling is scoped to the caller and booking only',
);
check(
  /readBoundedJsonObject[\s\S]*maximumRequestBodyBytes/.test(edge),
  'the request body is strictly bounded',
);
check(
  /minimumRequestIntervalMs = 20000[\s\S]*Route refresh is too frequent/.test(
    edge,
  ),
  'the proxy has a per-participant minimum request window',
);
check(
  /maximumRouteDistanceMeters = 200000/.test(edge) &&
    /distanceMeters\(origin, destination\) > maximumRouteDistanceMeters/.test(edge),
  'route requests are rejected outside the supported distance boundary',
);
check(
  /AbortController[\s\S]*10000[\s\S]*abortController\.signal/.test(edge),
  'provider calls have a ten-second abort boundary',
);
check(
  /minimumInterval = Duration\(seconds: 25\)/.test(policy) &&
    /meaningfulDisplacementMeters = 75/.test(policy) &&
    /stationaryRefreshInterval = Duration\(seconds: 90\)/.test(policy),
  'one centralized conservative refresh policy controls route costs',
);
check(
  /\[functions\.journey-route\][\s\S]*verify_jwt = true/.test(config),
  'the route function keeps platform JWT verification enabled',
);
check(
  !edge.includes('console.log(routeApiKey)') &&
    !edge.includes('console.error(routeApiKey)'),
  'the provider secret is never logged',
);

console.log('');
console.log(`JOURNEY ROUTE SECURITY CONTRACT: ${passed}/${passed} PASSED`);
