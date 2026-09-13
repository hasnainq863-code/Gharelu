import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

const support = fs.readFileSync(
  path.join(
    root,
    'lib',
    'features',
    'settings',
    'presentation',
    'screens',
    'support_screen.dart',
  ),
  'utf8',
);

const semanticSupport = support.replace(/'\s*'/g, '');

const web = fs.readFileSync(
  path.join(root, 'legal-web', 'support.html'),
  'utf8',
);

assert.match(semanticSupport, /Help & Support/);
assert.match(semanticSupport, /How do I report a booking issue\?/);
console.log('PASS 1: existing Help & Support screen and complaint entry remain intact');

assert.match(
  semanticSupport,
  /Open the relevant booking in Booking History and use the available report or complaint option/,
);
assert.match(
  semanticSupport,
  /Provide truthful and specific information about what happened/,
);
console.log('PASS 2: complaint submission guidance uses the existing booking-history path');

assert.match(semanticSupport, /open, reviewing, resolved or rejected/);
assert.match(
  semanticSupport,
  /does not by itself promise compensation, a refund, a legal outcome or a response time/,
);
console.log('PASS 3: actual complaint statuses are documented without inventing SLA or compensation');

assert.match(semanticSupport, /Servly is not an emergency-response service/);
assert.doesNotMatch(semanticSupport, /\b911\b|\b1122\b|\b15\b/);
console.log('PASS 4: urgent-safety guidance avoids inventing a universal emergency number');

assert.match(semanticSupport, /keep booking communication inside Servly/i);
assert.match(semanticSupport, /avoid sharing personal phone numbers/i);
console.log('PASS 5: communication guidance remains aligned with current product safety controls');

assert.match(semanticSupport, /official support\/legal\/privacy email/i);
assert.match(semanticSupport, /will be published before public launch/i);
assert.doesNotMatch(semanticSupport, /support@|privacy@|legal@|@gmail\.com/i);
console.log('PASS 6: support email remains transparently pending and is not invented');

assert.match(semanticSupport, /Safety & Community Standards/);
assert.match(semanticSupport, /Privacy Policy/);
assert.match(semanticSupport, /Terms & Conditions/);
console.log('PASS 7: Support points users to the existing policy framework');

assert.match(
  semanticSupport,
  /Account deletion is handled through Servly's separate deletion process/,
);
console.log('PASS 8: account deletion remains separated from ordinary support/complaint handling');

assert.match(web, /Servly Help, Support & Complaints/);
assert.match(web, /open, reviewing, resolved or rejected/);
assert.match(web, /Servly is not an emergency-response service/);
console.log('PASS 9: public support draft mirrors complaint and safety guidance');

assert.doesNotMatch(web, /support@|privacy@|legal@|@gmail\.com/i);
assert.doesNotMatch(
  web,
  /guaranteed response|within 24 hours|within 48 hours|refund guaranteed/i,
);
assert.doesNotMatch(web, /wallet|top-up|commission|cancellation penalty/i);
console.log('PASS 10: public draft invents no email, SLA, refund promise or excluded commercial rule');

console.log('');
console.log('PHASE 4B-B7 HELP / SUPPORT / COMPLAINT CONTRACT: 10/10 PASSED');