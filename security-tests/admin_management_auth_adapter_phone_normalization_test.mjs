import assert from 'node:assert/strict';

import { SupabaseAdminAuthAdapter } from '../supabase/functions/admin-management/adapters.mjs';

const root = Object.freeze({
  id: '4684be0a-1111-4111-8111-111111115bbc',
  // Hosted Supabase can expose the normalized phone without a leading "+".
  phone: '923154796657',
});

let listCalls = 0;

const client = {
  auth: {
    admin: {
      async listUsers({ page, perPage }) {
        listCalls += 1;
        assert.equal(page, 1);
        assert.equal(perPage, 1000);

        return {
          data: {
            users: [root],
          },
          error: null,
        };
      },
    },
  },
};

const adapter = new SupabaseAdminAuthAdapter(client);

for (const input of [
  '+923154796657',
  '923154796657',
  '03154796657',
]) {
  const found = await adapter.findByPhone(input);

  assert.ok(found, `Expected account match for ${input}`);
  assert.equal(found.id, root.id);
}

assert.equal(
  await adapter.findByPhone('+14155552671'),
  null,
  'Foreign/non-Pakistan number must fail closed.',
);

assert.equal(
  await adapter.findByPhone('not-a-phone'),
  null,
  'Malformed phone must fail closed.',
);

assert.equal(
  listCalls,
  3,
  'Invalid phone inputs must not query Supabase Auth.',
);

console.log(
  'ADMIN MANAGEMENT AUTH ADAPTER PHONE NORMALIZATION TEST: PASSED',
);