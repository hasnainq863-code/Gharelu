import assert from 'node:assert/strict';
import fs from 'node:fs';

const source = fs.readFileSync(
  new URL('../supabase/functions/firebase-auth-bridge/index.ts', import.meta.url),
  'utf8',
);
const configSource = fs.readFileSync(
  new URL('../supabase/config.toml', import.meta.url),
  'utf8',
);
const clientSource = fs.readFileSync(
  new URL(
    '../lib/features/auth/data/services/firebase_custom_auth_bridge.dart',
    import.meta.url,
  ),
  'utf8',
);

function includes(pattern, message) {
  assert.match(source, pattern, message);
}

includes(/request\.method === 'OPTIONS'/, 'CORS preflight remains supported');
includes(/request\.method !== 'POST'/, 'only POST mints a token');
includes(/const maximumRequestBodyBytes = 256;/,
  'request bodies have a small explicit limit');
includes(/readBoundedJsonObject\([\s\S]*maximumRequestBodyBytes[\s\S]*true/,
  'empty SDK requests are allowed but any body is bounded');
includes(/Object\.keys\(bodyResult\.body\)\.length !== 0/,
  'all client-supplied UID and privilege fields are rejected');
includes(/bodyResult\.kind === 'too-large'[\s\S]*413/,
  'oversized bodies are rejected before authentication work');
includes(/authorization[\s\S]*startsWith\('Bearer '\)/,
  'a bearer authorization scheme is mandatory');
includes(/const minimumAccessTokenLength = 32;/,
  'short bearer tokens are rejected');
includes(/const maximumAccessTokenLength = 8192;/,
  'oversized bearer tokens are rejected');
includes(/accessToken\.length < minimumAccessTokenLength[\s\S]*accessToken\.length > maximumAccessTokenLength[\s\S]*\/\\s\/\.test\(accessToken\)/,
  'bearer length and whitespace are bounded before validation');
includes(/supabase\.auth\.getUser\([\s\S]*accessToken/,
  'Supabase validates the presented bearer token');

includes(/SUPABASE_SERVICE_ROLE_KEY/,
  'the service-only rate-limit RPC uses server credentials');
includes(/bucket: 'auth_bridge_ip'[\s\S]*requestLimit: 30/,
  'unauthenticated bridge pressure is IP-limited');
includes(/bucket: 'auth_bridge_user'[\s\S]*requestLimit: 10/,
  'validated users are independently rate-limited');
includes(/enforceRateLimits\(admin, serviceRoleKey/,
  'server-side rate limits run before token minting');
includes(/'Retry-After': '300'/,
  'rate-limit responses tell clients when to retry');

includes(/const supabaseUserIdPattern =[\s\S]*\[0-9a-f\]\{8\}/,
  'the provider identity must have UUID shape');
includes(/supabaseUserIdPattern\.test\(uid\)/,
  'UUID validation runs before Firebase signing');
includes(/const payload = \{\s*uid,\s*\};/,
  'the Firebase custom claim payload contains only the validated UID');
includes(/new SignJWT\(payload\)/, 'the validated payload is signed');
includes(/\.setProtectedHeader\([\s\S]*alg: 'RS256'[\s\S]*typ: 'JWT'/,
  'Firebase token uses the required RS256 JWT header');
includes(/\.setIssuer\([\s\S]*firebaseClientEmail/,
  'service account email is the token issuer');
includes(/\.setSubject\([\s\S]*firebaseClientEmail/,
  'service account email is the token subject');
includes(/\.setAudience\([\s\S]*identitytoolkit\.googleapis\.com/,
  'Firebase Identity Toolkit is the only audience');
includes(/\.setIssuedAt\(now\)/, 'issued-at is server-authored');
includes(/\.setExpirationTime\(now \+ 3600\)/,
  'the custom token lifetime is one hour');

assert.doesNotMatch(source, /userError\.message/,
  'provider validation details are not logged');
assert.doesNotMatch(source, /firebase-auth-bridge error:[\s\S]*error,/,
  'raw caught exceptions are not logged');
includes(/safeError\(error\)/,
  'unexpected failures are reduced to a safe string');
includes(/error: 'Unable to create Firebase authentication token\.'/,
  'unexpected failures return a generic response');
includes(/'Cache-Control': 'no-store'/,
  'custom-token responses cannot be cached');
includes(/'X-Content-Type-Options': 'nosniff'/,
  'custom-token responses prevent MIME sniffing');

assert.match(configSource,
  /\[functions\.firebase-auth-bridge\][\s\S]*?verify_jwt = true/,
  'the platform JWT gate remains enabled');
assert.match(clientSource,
  /firebaseCustomToken[\s\S]*signInWithCustomToken/,
  'the existing client consumes only the returned Firebase custom token');

console.log('Firebase auth bridge security: 34 checks passed.');
