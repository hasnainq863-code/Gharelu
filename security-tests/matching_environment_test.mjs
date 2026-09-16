import assert from 'node:assert/strict';
import { test } from 'node:test';
import { assertMatchingEnvironment } from '../supabase/functions/_shared/matching_environment.mjs';
test('staging rejects production Firebase before accessing Firestore', () => {
 assert.throws(()=>assertMatchingEnvironment('https://uuqaqgqjsmtjgkocgblq.supabase.co','servly-c4e80'));
});
test('staging accepts only its verified Firebase project', () => {
 assert.doesNotThrow(()=>assertMatchingEnvironment('https://uuqaqgqjsmtjgkocgblq.supabase.co','servly-stg-260902-2320-225'));
 assert.throws(()=>assertMatchingEnvironment('https://uuqaqgqjsmtjgkocgblq.supabase.co',''));
});
test('production rejects staging Firebase', () => {
 assert.throws(()=>assertMatchingEnvironment('https://pyovisnvclkzqdzohawg.supabase.co','servly-stg-260902-2320-225'));
 assert.doesNotThrow(()=>assertMatchingEnvironment('https://pyovisnvclkzqdzohawg.supabase.co','servly-c4e80'));
});
