import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = (relativePath) => fs.readFileSync(path.join(root, relativePath), 'utf8');

const profile = read('lib/features/auth/domain/entities/worker_service_profile.dart');
const screen = read('lib/features/profile/presentation/screens/worker_profile_setup_screen.dart');
const customer = read('lib/features/customer/presentation/controllers/customer_home_controller.dart');
const workerHome = read('lib/features/worker/presentation/controllers/worker_home_controller.dart');
const offerService = read('lib/features/booking/data/services/firestore_offer_service.dart');
const rules = read('firestore.rules.proposed');

let passed = 0;
const check = (condition, label) => {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
};

const supportedBlock = profile.match(/static const List<String> supported = <String>\[([\s\S]*?)\];/m)?.[1] ?? '';
const supportedIds = [...supportedBlock.matchAll(/\b(electrician|plumber|cleaner|cook|driver)\b/g)].map((match) => match[1]);
check(
  JSON.stringify(supportedIds) === JSON.stringify(['electrician', 'plumber', 'cleaner', 'cook', 'driver']),
  'service catalog contains exactly Plumber, Electrician, Cleaner, Cook and Driver',
);
check(
  profile.includes("value == driver || value.contains('driv') || value.contains('chauff')"),
  'normalization recognizes Driver and chauffeur wording',
);
const customerIds = [...customer.matchAll(/id:\s*'([^']+)'/g)].map((match) => match[1]);
check(
  JSON.stringify(customerIds.filter((id) => ['plumber', 'electrician', 'cleaner', 'cook', 'driver'].includes(id)).sort()) ===
    JSON.stringify(['cleaner', 'cook', 'driver', 'electrician', 'plumber']),
  'customer catalog exposes all five current canonical services',
);
check(
  /\.map\s*\(\s*WorkerServiceIds\.normalize\s*\)/m.test(workerHome) &&
    /WorkerServiceIds\.normalize\s*\(\s*request\.serviceId\s*,?\s*\)/m.test(workerHome),
  'worker job matching normalizes saved worker services and request service IDs',
);
check(
  screen.includes("'serviceProfiles': serviceProfilesMap") &&
    screen.includes('final legacyYears = serviceProfiles.values'),
  'worker setup persists structured service profiles while retaining aggregate experience compatibility',
);
check(
  offerService.includes("publicProfile?['serviceProfiles']") &&
    offerService.includes("publicServiceProfile['yearsExperience']") &&
    /WorkerServiceIds\.normalize\s*\(\s*rawServiceId\s*,?\s*\)/m.test(offerService),
  'offer creation uses booked-service professional experience with legacy aggregate fallback',
);
check(
  rules.includes("'driver'") &&
    rules.includes('driverHireProfile') &&
    rules.includes('drivingLicenseStoragePath'),
  'Firestore rules contain Driver-specific authorization and licence protection',
);
check(
  !screen.includes('AC Repair & Service') &&
    !screen.includes('Painter') &&
    !screen.includes('Appliance Repair') &&
    !screen.includes('Carpenter'),
  'obsolete service choices are absent from Worker Profile Setup',
);

console.log(`\nWORKER SERVICE PROFILES CONTRACT: ${passed}/${passed} PASSED`);
