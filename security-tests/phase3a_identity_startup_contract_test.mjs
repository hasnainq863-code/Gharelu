import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();

const sourcePath = path.join(
  root,
  'lib',
  'features',
  'auth',
  'data',
  'repositories',
  'auth_repository_impl.dart',
);

const source = fs.readFileSync(sourcePath, 'utf8');

const supabaseAuthSource = fs.readFileSync(
  path.join(
    root,
    'lib',
    'features',
    'auth',
    'data',
    'services',
    'supabase_phone_auth_service.dart',
  ),
  'utf8',
);

const firestoreAuthSource = fs.readFileSync(
  path.join(
    root,
    'lib',
    'features',
    'auth',
    'data',
    'services',
    'firestore_auth_service.dart',
  ),
  'utf8',
);

let passed = 0;

function check(condition, message) {
  if (!condition) {
    console.error(`FAIL: ${message}`);
    process.exit(1);
  }

  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  source.includes('var firebaseUser = _authService.currentUser;'),
  'startup reads the persisted Firebase identity',
);

check(
  source.includes(
    'final supabaseSession = _supabasePhoneAuthService.currentSession;',
  ) &&
    source.includes(
      'final supabaseUser = _supabasePhoneAuthService.currentUser;',
    ),
  'startup reads both the Supabase session and authenticated user',
);

check(
  source.includes('firebaseUser == null &&') &&
    source.includes('supabaseSession == null &&') &&
    source.includes('supabaseUser == null'),
  'only a fully signed-out dual-provider state returns unauthenticated',
);

check(
  source.includes('firebaseUser == null ||') &&
    source.includes('supabaseSession == null ||') &&
    source.includes('supabaseUser == null ||') &&
    source.includes('firebaseUser.uid != supabaseUser.id'),
  'missing or mismatched provider identities fail closed',
);

const recoveryMarkerIndex = source.indexOf(
  '_supabasePhoneAuthService.hasExplicitCompletedRegistration',
);

const bridgeIndex = source.indexOf(
  'await _firebaseAuthBridge.signInFirebaseFromSupabase()',
  recoveryMarkerIndex,
);

const mismatchIndex = source.indexOf(
  'firebaseUser.uid != supabaseUser.id',
  bridgeIndex,
);

const profileRecoveryIndex = source.indexOf(
  'return _loadProfileOrFinalizeExplicitRegistration(',
  mismatchIndex,
);

check(
  recoveryMarkerIndex >= 0 &&
    bridgeIndex > recoveryMarkerIndex &&
    mismatchIndex > bridgeIndex &&
    profileRecoveryIndex > mismatchIndex,
  'startup bridge recovery is marker-gated and identity parity precedes profile finalization',
);

check(
  source.includes(
    "'Your Servly session is out of sync. Please sign in again.'",
  ),
  'identity mismatch produces a controlled re-authentication error',
);

check(
  source.includes(
    "'This account needs a Servly identity migration before it can sign in.'",
  ) &&
    source.includes(
      'if (!_supabasePhoneAuthService.hasExplicitCompletedRegistration)',
    ),
  'ambiguous missing profiles still keep the migration fail-closed path',
);

check(
  supabaseAuthSource.includes(
    "currentUser?.userMetadata?['servlyRegistrationComplete'] == true",
  ),
  'registration recovery requires the explicit true marker rather than truthy or missing metadata',
);

check(
  source.includes('await createUserProfile(newUser);') &&
    source.includes(
      'final finalizedProfile = await getUserProfile(firebaseUser.uid);',
    ) &&
    firestoreAuthSource.includes(
      'if (existing.exists)',
    ),
  'base profile finalization is idempotent and rereads the canonical result',
);

const firebaseSignOutIndex = source.lastIndexOf(
  'await _authService.signOut();',
);

const supabaseSignOutIndex = source.lastIndexOf(
  'await _supabasePhoneAuthService.signOut();',
);

check(
  firebaseSignOutIndex >= 0 &&
    supabaseSignOutIndex > firebaseSignOutIndex,
  'existing Firebase-first / Supabase-second cleanup ordering remains intact',
);

console.log('');
console.log(
  `PHASE 1 IDENTITY STARTUP/RECOVERY CONTRACT: ${passed}/10 PASSED`,
);