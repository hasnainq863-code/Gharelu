import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const rules = fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8');
const userTest = fs.readFileSync(
  path.join(root, 'security-tests/user_profile_update_security_test.mjs'),
  'utf8',
);
const publicTest = fs.readFileSync(
  path.join(root, 'security-tests/worker_public_profile_security_test.mjs'),
  'utf8',
);

let passed = 0;
const check = (condition, label) => {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
};

check(
  rules.includes('function ownerSelfUpdateAllowed()') &&
    rules.includes('? ownerRoleModeTransitionAllowed()') &&
    rules.includes('? ownerWorkerVerificationUpdateAllowed()') &&
    rules.includes(': ownerSimpleProfileUpdateAllowed()'),
  'self user writes are deterministically routed by update category',
);

check(
  /request\.auth\.uid == userId\s*\?\s*\(resource\.data\.get\('accountStatus'/m.test(rules) &&
    /:\s*\(admin\(\) && adminProfileUpdateAllowed\(\)\)/m.test(rules),
  'self and admin user writes use mutually exclusive ternary branches',
);

check(
  rules.includes("((oldStatus == null) || (oldStatus == 'rejected'))") &&
    rules.includes("newStatus == 'pending'") &&
    rules.includes('validWorkerServiceProfiles(newData)'),
  'professional-data resubmission is limited to initial or rejected workers',
);

check(
  rules.includes('function workerPublicUpdateAllowed(workerId)') &&
    rules.includes('request.auth.uid == workerId') &&
    rules.includes('? (workerPublicSelfFieldsAllowed()') &&
    rules.includes('? validPublicRatingUpdate(workerId)') &&
    rules.includes(': (admin() && workerPublicAdminUpdateAllowed())'),
  'public profile writes route to exactly one owner, rating, or admin path',
);

check(
  rules.includes("nextUser.get('verificationStatus', null) == 'pending'") &&
    /newData\.get\('verificationStatus', null\)\s*== nextUser\.get\('verificationStatus', null\)/m.test(rules),
  'worker public self-update requires an atomic matching pending private profile',
);

check(
  userTest.includes(
    'PASS 7: approved modern-schema worker cannot alter verification-sensitive data',
  ) &&
    userTest.includes('serviceProfiles: {') &&
    userTest.includes("verificationStatus: 'pending'"),
  'approved modern-schema private profile mutation has a focused denial test',
);

check(
  publicTest.includes(
    'PASS 3A: approved worker cannot reset public verification status',
  ),
  'approved public status-only reset has a focused denial test',
);

console.log('');
console.log(
  `WORKER PROFILE DETERMINISTIC ROUTING CONTRACT: ${passed}/${passed} PASSED`,
);
