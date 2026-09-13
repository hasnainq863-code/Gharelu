import assert from 'node:assert/strict';
import fs from 'node:fs';

const source = fs.readFileSync(
  new URL('../supabase/functions/check-phone/index.ts', import.meta.url),
  'utf8',
);
const sharedSource = fs.readFileSync(
  new URL('../supabase/functions/_shared/edge_security.ts', import.meta.url),
  'utf8',
);
const configSource = fs.readFileSync(
  new URL('../supabase/config.toml', import.meta.url),
  'utf8',
);

function functionBody(name) {
  const declaration = source.indexOf(`function ${name}`);
  assert.notEqual(declaration, -1, `${name} must exist`);
  const openingBrace = source.indexOf('{', declaration);
  let depth = 0;
  for (let index = openingBrace; index < source.length; index += 1) {
    if (source[index] === '{') depth += 1;
    if (source[index] === '}') depth -= 1;
    if (depth === 0) return source.slice(openingBrace + 1, index);
  }
  throw new Error(`Could not parse ${name}`);
}

const normalizePhone = new Function(
  'maximumPhoneInputLength',
  'value',
  functionBody('normalizePakistaniPhone'),
).bind(null, 32);

assert.equal(normalizePhone('+923001234567'), '+923001234567');
assert.equal(normalizePhone('923001234567'), '+923001234567');
assert.equal(normalizePhone('03001234567'), '+923001234567');
assert.equal(normalizePhone('+92 (300) 123-4567'), '+923001234567');
for (const invalid of [
  null,
  '',
  '+92300123456',
  '+9230012345678',
  '+12025550123',
  '0300<script>',
  '0'.repeat(33),
]) {
  assert.equal(normalizePhone(invalid), null, `accepted invalid value: ${invalid}`);
}

assert.match(source, /const maximumRequestBodyBytes = 256;/);
assert.match(source, /readBoundedJsonObject\([\s\S]*maximumRequestBodyBytes/);
assert.match(source, /bodyResult\.kind === 'too-large'[\s\S]*413/);
assert.match(source, /Object\.keys\(bodyResult\.body\)[\s\S]*key === 'phone'/);
assert.match(source, /Object\.keys\(bodyResult\.body\)\.length !== 1/);
assert.match(source, /bucket: 'check_phone_phone'[\s\S]*requestLimit: 5/);
assert.match(source, /bucket: 'check_phone_ip'[\s\S]*requestLimit: 30/);
assert.match(source, /enforceRateLimits\(admin, serviceRoleKey, limits\)/);
assert.match(source, /servly_phone_account_exists/);
assert.match(source, /return jsonResponse\(\{ exists \}\)/);
assert.doesNotMatch(source, /listUsers\(/);
assert.doesNotMatch(source, /user\.email|user\.id|user_metadata\?\./);
assert.doesNotMatch(source, /console\.error\([\s\S]{0,80}error\)/);
assert.match(source, /'Cache-Control': 'no-store'/);
assert.match(source, /'X-Content-Type-Options': 'nosniff'/);
assert.match(source, /'Retry-After': '600'/);

assert.match(sharedSource, /crypto\.subtle\.digest\('SHA-256'/);
assert.match(sharedSource, /target_identifier_hash: identifierHash/);
assert.match(sharedSource, /request\.body\.getReader\(\)/);
assert.match(sharedSource, /receivedBytes > maximumBytes/);
assert.match(configSource,
  /\[functions\.check-phone\][\s\S]*?verify_jwt = false/,
);

console.log('Check-phone security: 31 checks passed.');
