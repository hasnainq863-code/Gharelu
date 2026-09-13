import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const docs = path.join(root, 'docs', 'legal', 'store_submission');

const status = JSON.parse(
  fs.readFileSync(path.join(docs, 'store_submission_status.json'), 'utf8'),
);
const matrix = fs.readFileSync(
  path.join(docs, 'phase4b_b8_store_submission_matrix.md'),
  'utf8',
);
const play = fs.readFileSync(
  path.join(docs, 'google_play_data_safety_draft.md'),
  'utf8',
);
const apple = fs.readFileSync(
  path.join(docs, 'apple_app_privacy_draft.md'),
  'utf8',
);
const audience = fs.readFileSync(
  path.join(docs, 'store_age_target_audience_decision.md'),
  'utf8',
);

assert.equal(status.phase, '4B-B8');
assert.equal(status.submission_performed, false);
assert.equal(status.play_console_updated, false);
assert.equal(status.app_store_connect_updated, false);
console.log('PASS 1: B8 is explicitly preparation-only and claims no store submission');

assert.equal(
  status.privacy_policy_url,
  'https://servly-c4e80.web.app/privacy',
);
assert.equal(
  status.external_account_deletion_url,
  'https://servly-c4e80.web.app/delete-account',
);
console.log('PASS 2: live Privacy and external deletion URLs are recorded exactly');

assert.equal(status.official_support_legal_privacy_email_status, 'TBD');
assert.equal(
  status.controlled_real_account_deletion_e2e_status,
  'DEFERRED_BY_USER',
);
console.log('PASS 3: email and real deletion E2E blockers remain unresolved/deferred');

assert.match(play, /DRAFT - NOT SUBMITTED/);
assert.match(play, /Account deletion web resource/);
assert.match(play, /Phone number \| COLLECTED/);
assert.match(play, /Precise location \| COLLECTED/);
assert.match(play, /Other in-app messages \| COLLECTED/);
console.log('PASS 4: Google Play draft maps core known Servly data without claiming submission');

assert.match(play, /App interactions \| VERIFY/);
assert.match(play, /Crash logs\/Diagnostics \| VERIFY/);
assert.match(play, /Advertising data \| NO BASED ON CURRENT AUDIT/);
console.log('PASS 5: analytics, diagnostics and advertising are not guessed');

assert.match(apple, /DRAFT - NOT SUBMITTED/);
assert.match(apple, /Phone Number \| COLLECTED/);
assert.match(apple, /Precise Location \| COLLECTED/);
assert.match(apple, /Emails or Text Messages \| COLLECTED/);
assert.match(apple, /Customer Support \| COLLECTED/);
console.log('PASS 6: Apple draft maps core known data and private chat correctly');

assert.match(apple, /ordinary verification selfie is not automatically biometric processing/);
assert.match(apple, /do not mark biometric use unless/i);
console.log('PASS 7: worker verification selfie is not falsely declared as biometric processing');

assert.match(audience, /DECISION REQUIRED/);
assert.match(audience, /not the same thing.*designed for children/is);
assert.match(audience, /Families-policy requirements/);
console.log('PASS 8: target-audience decision stays open and child-directed status is not invented');

assert.match(matrix, /Terms, Support and Community Standards public pages/);
assert.match(matrix, /hold until official email alignment/);
assert.match(matrix, /controlled real-account E2E/);
console.log('PASS 9: public legal/contact synchronization and deferred E2E remain launch gates');

for (const text of [matrix, play, apple, audience]) {
  assert.doesNotMatch(text, /support@servly|privacy@servly|legal@servly|@gmail\.com/i);
  assert.doesNotMatch(text, /store submission complete|play console complete|app store connect complete/i);
}
console.log('PASS 10: B8 invents no official email and no false completion claim');

console.log('');
console.log('PHASE 4B-B8 STORE PRIVACY / SUBMISSION CONTRACT: 10/10 PASSED');
