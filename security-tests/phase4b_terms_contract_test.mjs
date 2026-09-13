import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

const dart = fs.readFileSync(
  path.join(root, 'lib', 'features', 'settings', 'presentation', 'screens', 'terms_screen.dart'),
  'utf8',
);

// Dart concatenates adjacent string literals at compile time. Normalize the
// source-level boundaries before checking user-visible legal wording.
const semanticDart = dart.replace(/'\s*'/g, '');

const webTerms = fs.readFileSync(
  path.join(root, 'legal-web', 'terms.html'),
  'utf8',
);

assert.match(semanticDart, /class TermsScreen extends StatelessWidget/);
assert.match(semanticDart, /20 August 2026/);
console.log('PASS 1: Terms screen remains production-style and dated');

assert.doesNotMatch(semanticDart, /Development notice/);
assert.doesNotMatch(semanticDart, /Terms being prepared/);
assert.doesNotMatch(semanticDart, /not a final legal agreement/i);
console.log('PASS 2: development-placeholder warnings remain removed');

assert.match(semanticDart, /technology marketplace/);
assert.match(semanticDart, /independent workers or service providers/);
assert.match(semanticDart, /does not itself perform every listed home service/);
console.log('PASS 3: marketplace role and independent-worker model remain explicit');

assert.match(semanticDart, /parent or legal guardian/i);
assert.match(semanticDart, /legal capacity/i);
console.log('PASS 4: minor and legal-capacity safeguard remains present');

assert.match(
  semanticDart,
  /These Terms are governed by the laws of Pakistan/,
);
assert.match(
  semanticDart,
  /competent courts of Islamabad, Pakistan have non-exclusive jurisdiction/,
);
console.log('PASS 5: Pakistan law and non-exclusive Islamabad forum are finalized');

assert.match(
  semanticDart,
  /court, consumer authority, tribunal or remedy that applicable law makes available or mandatory/,
);
assert.match(
  semanticDart,
  /does not waive statutory rights or limitation periods/,
);
console.log('PASS 6: mandatory consumer/statutory forums and limitation rights are preserved');

assert.doesNotMatch(
  semanticDart,
  /governing-law wording, exclusive or non-exclusive forum/,
);
assert.doesNotMatch(
  semanticDart,
  /must be completed before public launch.*governing/i,
);
console.log('PASS 7: jurisdiction is no longer an unresolved launch blocker');

assert.match(
  semanticDart,
  /official support\/legal\/privacy email/,
);
assert.match(
  semanticDart,
  /has not yet been selected and must be published before public launch/,
);
console.log('PASS 8: real support/legal/privacy email remains the only legal-copy blocker');

assert.match(
  semanticDart,
  /do not create any wallet, top-up or commission rule/i,
);
assert.match(
  semanticDart,
  /specific cancellation consequence must be separately displayed/i,
);
console.log('PASS 9: excluded commercial and penalty rules are still not invented');

assert.match(webTerms, /governed by the laws of Pakistan/);
assert.match(webTerms, /non-exclusive jurisdiction/);
assert.match(webTerms, /consumer authority, tribunal or remedy/);
assert.match(
  webTerms,
  /Official support\/legal email:<\/strong> To be published before public launch/,
);
console.log('PASS 10: public Terms draft mirrors finalized jurisdiction and unresolved contact state');

console.log('');
console.log('PHASE 4B-B5 JURISDICTION ALIGNMENT CONTRACT: 10/10 PASSED');