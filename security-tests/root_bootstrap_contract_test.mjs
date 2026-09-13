import assert from 'node:assert/strict';
import { normalizePakistaniPhone } from '../scripts/bootstrap_root_admin.mjs';

assert.equal(normalizePakistaniPhone('0300 1234567'), '+923001234567');
assert.equal(normalizePakistaniPhone('923001234567'), '+923001234567');
assert.equal(normalizePakistaniPhone('+923001234567'), '+923001234567');
assert.equal(normalizePakistaniPhone('+14155552671'), null);
assert.equal(normalizePakistaniPhone('03001234567 --create'), null);
console.log('ROOT BOOTSTRAP CONTRACT TEST: PASSED');
