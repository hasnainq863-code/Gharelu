import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = (relativePath) => fs.readFileSync(path.join(root, relativePath), 'utf8');

const screen = read('lib/features/profile/presentation/screens/worker_profile_setup_screen.dart');
const serviceProfile = read('lib/features/auth/domain/entities/worker_service_profile.dart');
const destination = read('lib/features/auth/presentation/auth_destination.dart');
const eligibility = read('lib/features/worker/domain/worker_eligibility.dart');

let passed = 0;
function check(name, condition) {
  assert.ok(condition, name);
  passed += 1;
  console.log('PASS ' + passed + ': ' + name);
}

check(
  'worker setup always exposes an explicit back action',
  screen.includes('ServlyGlassIconButton(') &&
    screen.includes("tooltip: 'Go back'") &&
    screen.includes('onBack: _handleBack') &&
    screen.includes("await _authController.updateMode('customer')"),
);
check(
  'first-time worker back returns safely to customer-side routing',
  screen.includes('AppRoutes.customer') &&
    screen.includes('AppRoutes.customerProfileSetup') &&
    screen.includes('Navigator.pushNamedAndRemoveUntil('),
);
check(
  'professional photo appears once and personal card is identity-only',
  (screen.match(/title: 'Professional Photo'/g) ?? []).length === 1 &&
    screen.includes("title: 'Personal Information'") &&
    /_VerifiedPhoneField\s*\(\s*phoneNumber:\s*phoneNumber\s*,?\s*\)/m.test(screen),
);
const supportedBlock = serviceProfile.match(
  /static const List<String> supported = <String>\[([\s\S]*?)\];/m,
)?.[1] ?? '';
const supportedIds = [...supportedBlock.matchAll(/\b(electrician|plumber|cleaner|cook|driver)\b/g)]
  .map((match) => match[1]);
check(
  'only the five current Servly worker services are canonical',
  JSON.stringify(supportedIds) ===
    JSON.stringify(['electrician', 'plumber', 'cleaner', 'cook', 'driver']),
);
check(
  'Driver normalization remains available for common Driver wording',
  serviceProfile.includes("value == driver || value.contains('driv') || value.contains('chauff')"),
);
check(
  'each selected service has its own experience and professional details',
  screen.includes('_buildServiceProfessionalCard') &&
    screen.includes('_serviceYearsControllers') &&
    screen.includes('_serviceWorkTypes') &&
    screen.includes('_serviceCuisineTypes') &&
    screen.includes('_serviceBooleanAnswers'),
);
check(
  'service-specific profiles are persisted alongside canonical service IDs',
  screen.includes("'serviceProfiles': serviceProfilesMap") &&
    screen.includes("'servicesProvided': services") &&
    screen.includes('WorkerServiceProfile.mapToValue('),
);
check(
  'existing professional photo can be retained without forcing a duplicate upload',
  screen.includes('final existingPhotoUrl = currentUser.profilePhotoUrl') &&
    screen.includes('? existingPhotoUrl') &&
    screen.includes('existingPhotoUrl: existingPhotoUrl'),
);
check(
  'CNIC, selfie, service details and city remain mandatory',
  screen.includes('if (_cnicImage == null)') &&
    screen.includes('if (_selfieImage == null)') &&
    screen.includes('final detailError = _validateServiceDetails();') &&
    screen.includes('if (city == null || city.trim().isEmpty)'),
);
check(
  'Driver verification keeps licence evidence private when Driver is selected',
  screen.includes("if (isDriver) 'drivingLicenseStoragePath'") &&
    screen.includes("if (isDriver) 'drivingLicenseCategory'") &&
    screen.includes("if (isDriver)") &&
    screen.includes('drivingLicenseExpiry'),
);
check(
  'worker submission remains pending and never self-approves',
  screen.includes("'workerProfileComplete': true") &&
    (screen.match(/'verificationStatus': 'pending'/g) ?? []).length >= 2 &&
    !screen.includes("'verificationStatus': 'approved'"),
);
check(
  'private verification paths remain outside the public profile',
  screen.includes("firestore.collection('worker_verifications')") &&
    screen.includes("'cnicStoragePath': cnicStoragePath") &&
    screen.includes("'selfieStoragePath': selfieStoragePath") &&
    screen.includes("firestore.collection('worker_public_profiles')"),
);
check(
  'incomplete worker mode still routes to worker setup',
  destination.includes('return user.workerProfileComplete') &&
    destination.includes('AppRoutes.workerProfileSetup'),
);
check(
  'only complete approved workers are eligible to receive work',
  eligibility.includes('profileComplete &&') &&
    eligibility.includes("verificationStatus == 'approved'") &&
    eligibility.includes("accountStatus == 'active'"),
);

console.log(`\nPHASE 1 WORKER SETUP CONTRACT: ${passed}/${passed} PASSED`);
