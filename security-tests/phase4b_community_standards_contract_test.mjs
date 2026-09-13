import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

const screen = fs.readFileSync(
  path.join(root, 'lib', 'features', 'settings', 'presentation', 'screens', 'community_standards_screen.dart'),
  'utf8',
);
const routes = fs.readFileSync(path.join(root, 'lib', 'core', 'routes', 'app_routes.dart'), 'utf8');
const router = fs.readFileSync(path.join(root, 'lib', 'app', 'app_router.dart'), 'utf8');
const settings = fs.readFileSync(
  path.join(root, 'lib', 'features', 'settings', 'presentation', 'screens', 'settings_screen.dart'),
  'utf8',
);
const terms = fs.readFileSync(
  path.join(root, 'lib', 'features', 'settings', 'presentation', 'screens', 'terms_screen.dart'),
  'utf8',
);
const web = fs.readFileSync(path.join(root, 'legal-web', 'community-standards.html'), 'utf8');

const semanticScreen = screen.replace(/'\s*'/g, '');
const semanticTerms = terms.replace(/'\s*'/g, '');

assert.match(screen, /class CommunityStandardsScreen extends StatelessWidget/);
assert.match(screen, /20 August 2026/);
console.log('PASS 1: standalone dated Safety & Community Standards screen exists');

assert.match(routes, /communityStandards\s*=\s*'\/community-standards'/);
assert.match(router, /community_standards_screen\.dart/);
assert.match(router, /case AppRoutes\.communityStandards:/);
assert.match(router, /CommunityStandardsScreen/);
console.log('PASS 2: route constant and router destination are wired');

assert.match(settings, /Safety & Community Standards/);
assert.match(settings, /AppRoutes\.communityStandards/);
console.log('PASS 3: Settings exposes the standards to users');

assert.match(semanticScreen, /Harassment, threats, intimidation/);
assert.match(semanticScreen, /discriminatory abuse/);
assert.match(semanticScreen, /retaliation are not permitted/);
console.log('PASS 4: respect, anti-harassment and anti-discrimination conduct are explicit');

assert.match(semanticScreen, /Workers must offer only services they are competent and legally able to perform/);
assert.match(semanticScreen, /Customers must not request unlawful, violent, exploitative or clearly unsafe work/);
console.log('PASS 5: customer and worker safety responsibilities are bilateral');

assert.match(semanticScreen, /Do not deliberately bypass Servly controls that hide phone numbers/);
assert.match(semanticScreen, /Location and live-tracking features may be used only/);
console.log('PASS 6: communication and location safety align with current product controls');

assert.match(semanticScreen, /Reviews, ratings and complaints must relate to genuine experience/);
assert.match(semanticScreen, /Fraud, theft, scams, account abuse/);
console.log('PASS 7: review manipulation, fraud and platform abuse are covered');

assert.match(semanticScreen, /Servly is not an emergency-response service/);
assert.doesNotMatch(semanticScreen, /\b911\b|\b1122\b|\b15\b/);
console.log('PASS 8: emergency guidance is safe without inventing a universal emergency number');

assert.match(semanticTerms, /Safety & Prohibited Conduct/);
assert.match(semanticTerms, /Personal information is handled under the Servly Privacy Policy/);
assert.match(semanticScreen, /supplement the Servly Terms & Conditions and Privacy Policy/);
console.log('PASS 9: standards align with Terms and Privacy without replacing them');

assert.match(web, /Servly Safety & Community Standards/);
assert.match(web, /Servly is not an emergency-response service/);
assert.doesNotMatch(web, /support@|privacy@|legal@|@gmail\.com/i);
assert.doesNotMatch(web, /wallet|top-up|commission|cancellation penalty/i);
console.log('PASS 10: public draft exists without inventing email or excluded commercial rules');

console.log('');
console.log('PHASE 4B-B6 SAFETY & COMMUNITY STANDARDS CONTRACT: 10/10 PASSED');
