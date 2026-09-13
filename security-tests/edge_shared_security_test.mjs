import assert from 'node:assert/strict';
import fs from 'node:fs';

const sharedPath = new URL(
  '../supabase/functions/_shared/firebase_admin.ts',
  import.meta.url,
);
const source = fs.readFileSync(sharedPath, 'utf8');

function functionBody(name) {
  const declaration = source.indexOf(`export function ${name}`);
  assert.notEqual(declaration, -1, `${name} must remain exported`);
  const openingBrace = source.indexOf('{', declaration);
  let depth = 0;
  for (let index = openingBrace; index < source.length; index += 1) {
    if (source[index] === '{') depth += 1;
    if (source[index] === '}') depth -= 1;
    if (depth === 0) return source.slice(openingBrace + 1, index);
  }
  throw new Error(`Could not parse ${name}`);
}

const environment = new Map();
const Deno = { env: { get: (name) => environment.get(name) } };
const verifyCronRequest = new Function(
  'Deno',
  'TextEncoder',
  'request',
  functionBody('verifyCronRequest'),
).bind(null, Deno, TextEncoder);

function requestWith(secret) {
  return new Request('https://example.invalid', {
    headers: secret == null ? {} : { 'x-servly-cron-secret': secret },
  });
}

function verify(expected, provided) {
  environment.clear();
  if (expected != null) environment.set('SERVLY_CRON_SECRET', expected);
  return verifyCronRequest(requestWith(provided));
}

assert.equal(verify(undefined, undefined), false, 'missing secrets fail closed');
assert.equal(verify('a'.repeat(31), 'a'.repeat(31)), false, 'weak secret rejected');
assert.equal(verify('a'.repeat(32), undefined), false, 'missing header rejected');
assert.equal(verify('a'.repeat(32), 'a'.repeat(32)), true, '32-byte secret accepted');
assert.equal(verify('a'.repeat(32), 'b'.repeat(32)), false, 'wrong secret rejected');
assert.equal(verify('a'.repeat(32), 'a'.repeat(33)), false, 'wrong length rejected');
assert.equal(verify('x'.repeat(512), 'x'.repeat(512)), true, '512-byte maximum accepted');
assert.equal(verify('x'.repeat(513), 'x'.repeat(513)), false, 'oversized secret rejected');
assert.equal(verify('é'.repeat(16), 'é'.repeat(16)), true, 'minimum is measured in bytes');
assert.equal(verify('é'.repeat(16), 'è'.repeat(16)), false, 'UTF-8 values are compared');

const jsonResponse = new Function(
  'Response',
  'body',
  'status',
  functionBody('jsonResponse'),
).bind(null, Response);
const response = jsonResponse({ ok: true }, 202);
assert.equal(response.status, 202);
assert.equal(response.headers.get('cache-control'), 'no-store');
assert.equal(response.headers.get('content-type'), 'application/json');
assert.equal(response.headers.get('x-content-type-options'), 'nosniff');
assert.deepEqual(await response.json(), { ok: true });

console.log('Edge shared security: 14 checks passed.');
