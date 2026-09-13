import assert from 'node:assert/strict';
import fs from 'node:fs';

const source = fs.readFileSync(
  new URL('../supabase/functions/sync-tracking-session/index.ts', import.meta.url),
  'utf8',
);
const sharedSource = fs.readFileSync(
  new URL('../supabase/functions/_shared/firebase_admin.ts', import.meta.url),
  'utf8',
);
const configSource = fs.readFileSync(
  new URL('../supabase/config.toml', import.meta.url),
  'utf8',
);

let passed = 0;
function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(/request\.method !== 'POST'/.test(source), 'only POST is accepted');
check(/authorization\?\.startsWith\('Bearer '\)/.test(source), 'a bearer authorization scheme is mandatory');
check(/const minimumAccessTokenLength = 32;/.test(source), 'short bearer tokens are rejected locally');
check(/const maximumAccessTokenLength = 8192;/.test(source), 'oversized bearer tokens are rejected locally');
check(/accessToken\.length < minimumAccessTokenLength[\s\S]*accessToken\.length > maximumAccessTokenLength[\s\S]*\/\\s\/\.test\(accessToken\)/.test(source), 'bearer length and whitespace bounds run before provider validation');
check(/callerClient\.auth\.getUser\(accessToken\)/.test(source), 'Supabase validates the presented bearer token');
check(/const maximumRequestBodyBytes = 2048;/.test(source), 'request bodies have a small fixed limit');
check(/readBoundedJsonObject\([\s\S]*maximumRequestBodyBytes/.test(source), 'the handler uses the bounded streaming parser');
check(/request\.headers\.get\('content-length'\)/.test(source), 'declared body length is checked');
check(/request\.body\.getReader\(\)/.test(source), 'body parsing is streaming rather than unbounded request.json');
check(/byteLength \+= value\.byteLength[\s\S]*byteLength > maximumBytes/.test(source), 'actual streamed bytes are bounded independently of headers');
check(/await reader\.cancel\(\)[\s\S]*kind: 'too-large'/.test(source), 'oversized streaming bodies are cancelled');
check(/new TextDecoder\('utf-8', \{ fatal: true \}\)/.test(source), 'malformed UTF-8 is rejected');
check(/value == null[\s\S]*typeof value !== 'object'[\s\S]*Array\.isArray\(value\)/.test(source), 'only JSON objects reach booking parsing');
check(!/await request\.json\(\)/.test(source), 'the old unbounded JSON parser is absent');
check(/\^\[A-Za-z0-9_-\]\{6,128\}\$/.test(source), 'booking identifiers are path-safe and bounded');
check(/const userIdPattern =[\s\S]*\[0-9a-f\]\{8\}/.test(source), 'the validated Supabase identity must be a UUID');
check(/firestore\.getDocument\(`bookings\/\$\{bookingId\}`\)/.test(source), 'canonical private booking state is authoritative');
check(!source.includes('assignmentId'), 'assignment-based tracking identity compatibility is absent');
check(/const trackingId = bookingId;/.test(source), 'tracking identity is exactly the canonical booking identity');
check(/callerId !== customerId && callerId !== workerId/.test(source), 'only the booking customer or selected worker is authorized');
const accessDeniedCalls = source.match(/return bookingAccessDenied\(\);/g) ?? [];
check(accessDeniedCalls.length === 2, 'missing and inaccessible bookings share the same denial path');
check(/function bookingAccessDenied\(\)[\s\S]*'Booking access denied\.'[\s\S]*403/.test(source), 'the shared denial has one generic status and body');
check(!/Booking not found|status[^\n]*404|, 404\)/.test(source), 'the booking-existence oracle is absent');
check(/\.from\('tracking_sessions'\)\.upsert\([\s\S]*booking_id: trackingId[\s\S]*customer_id: customerId[\s\S]*worker_id: workerId[\s\S]*status/.test(source), 'active synchronization binds trusted booking participants and status');
check(/admin\.rpc\('servly_close_tracking_session'[\s\S]*target_booking_id: trackingId[\s\S]*terminal_status: status/.test(source), 'terminal synchronization uses the tested atomic RPC');
check(!/\.from\('worker_locations'\)\.delete\(/.test(source), 'terminal cleanup never deletes location separately');
check(!/\.from\('tracking_sessions'\)[\s\S]{0,120}\.update\(/.test(source), 'terminal cleanup never updates the session separately');
check(/if \(error\) throw new Error\('Unable to close tracking authorization\.'\)/.test(source), 'RPC errors fail closed');
check(/jsonResponse\(\{ error: 'Tracking authorization is unavailable\.' \}, 500\)/.test(source), 'unexpected failures return a generic response');
check(/'Cache-Control': 'no-store'/.test(sharedSource), 'shared JSON responses disable caching');
check(/'X-Content-Type-Options': 'nosniff'/.test(sharedSource), 'shared JSON responses prevent MIME sniffing');
check(/\[functions\.sync-tracking-session\][\s\S]*?verify_jwt = true/.test(configSource), 'the platform JWT gate remains enabled');

console.log('');
console.log(`SYNC TRACKING SECURITY CONTRACT: ${passed}/${passed} PASSED`);
