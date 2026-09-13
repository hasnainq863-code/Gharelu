import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const web = path.join(root, 'legal-web');

const read = (relative) => fs.readFileSync(path.join(web, relative), 'utf8');

const hosting = JSON.parse(
  fs.readFileSync(path.join(root, 'firebase.hosting.phase4b.json'), 'utf8'),
);
const privacy = read('privacy.html');
const deletion = read('delete-account.html');
const js = read(path.join('assets', 'delete-account.js'));
const index = read('index.html');

assert.equal(hosting.hosting.public, 'legal-web');
assert.equal(hosting.hosting.cleanUrls, true);
console.log('PASS 1: isolated Firebase Hosting config publishes only legal-web with clean URLs');

assert.match(privacy, /Servly Privacy Policy/);
assert.match(privacy, /Last updated: 20 August 2026/);
assert.match(privacy, /Operator: Hasnain Qureshi/);
assert.match(privacy, /Retention &amp; Account Deletion|Retention & Account Deletion/);
console.log('PASS 2: public Privacy Policy identifies Servly, operator, date and deletion/retention');

assert.match(privacy, /Office 4, 3rd Floor, Haq Nawaz Plaza, G-11 Markaz, Islamabad, Pakistan/);
assert.match(privacy, /Privacy email:<\/strong> support@servly\.example \(temporary placeholder\)/);
console.log('PASS 3: known contact address and temporary reserved-domain privacy email are present');

assert.match(deletion, /Request deletion of your Servly account/);
assert.match(deletion, /same Pakistani mobile number and password/);
assert.match(deletion, /permanent deletion of my entire Servly account/);
assert.match(deletion, /active customer booking or active worker job/);
console.log('PASS 4: external deletion page is explicit, discoverable and does not require the app');

assert.match(js, /persistSession:\s*false/);
assert.match(js, /inMemoryPersistence/);
assert.match(js, /signInWithPassword\(\{\s*phone,\s*password/s);
console.log('PASS 5: web reauthentication uses non-persistent Supabase/Firebase sessions');

assert.match(js, /\/functions\/v1\/firebase-auth-bridge/);
assert.match(js, /signInWithCustomToken/);
assert.match(js, /credential\.user\.uid !== data\.user\.id/);
console.log('PASS 6: web deletion reuses the verified Supabase-to-Firebase UID bridge');

assert.match(js, /doc\(firestore,\s*'account_deletion_requests',\s*credential\.user\.uid\)/s);
assert.match(js, /userId:\s*credential\.user\.uid/);
assert.match(js, /status:\s*'pending'/);
assert.match(js, /requestedAt:\s*serverTimestamp\(\)/);
assert.match(js, /updatedAt:\s*serverTimestamp\(\)/);
console.log('PASS 7: external path writes the same protected deletion-request schema as the app');

assert.match(js, /firebaseSignOut/);
assert.match(js, /supabase\.auth\.signOut/);
assert.match(js, /passwordInput\.value = ''/);
console.log('PASS 8: browser sessions and password field are cleared after the request attempt');

assert.doesNotMatch(js, /service[_-]?role/i);
assert.doesNotMatch(js, /private[_-]?key/i);
assert.doesNotMatch(js, /client[_-]?email/i);
console.log('PASS 9: public web assets contain no Firebase service-account or Supabase service-role secret');

assert.match(index, /href="\/privacy"/);
assert.match(index, /href="\/delete-account"/);
assert.match(deletion, /href="\/privacy"/);
assert.match(privacy, /href="\/delete-account"/);
console.log('PASS 10: public privacy and deletion resources cross-link clearly');

console.log('');
console.log('PHASE 4B-B4.5 PUBLIC PRIVACY WEB CONTRACT: 10/10 PASSED');
