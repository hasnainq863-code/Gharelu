import { FirestoreAdminClient } from '../supabase/functions/_shared/firebase_admin.ts';

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

function makeClient(responseText: string): FirestoreAdminClient {
  const client = Object.create(
    FirestoreAdminClient.prototype,
  ) as FirestoreAdminClient;

  Object.defineProperty(client, 'databaseRoot', {
    value: 'projects/test-project/databases/(default)',
    writable: false,
    configurable: true,
  });

  Object.defineProperty(client, 'request', {
    value: async () =>
      new Response(responseText, {
        status: 200,
        headers: {
          'content-type': 'application/json',
        },
      }),
    writable: false,
    configurable: true,
  });

  return client;
}

const foundName =
  'projects/test-project/databases/(default)/documents/users/user-a';

const missingName =
  'projects/test-project/databases/(default)/documents/users/user-b';

const arrayResponse = JSON.stringify(
  [
    {
      found: {
        name: foundName,
        fields: {
          isAdmin: {
            booleanValue: true,
          },
        },
      },
      readTime: '2026-09-03T00:00:00Z',
    },
    {
      missing: missingName,
      readTime: '2026-09-03T00:00:00Z',
    },
  ],
  null,
  2,
);

const arrayClient = makeClient(arrayResponse);

const arrayResult = await arrayClient.batchGet(
  ['users/user-a', 'users/user-b'],
  'test-transaction',
);

assert(
  arrayResult.size === 2,
  'JSON-array batchGet must preserve requested result cardinality.',
);

assert(
  arrayResult.get('users/user-a')?.name === foundName,
  'JSON-array batchGet must resolve the found document.',
);

assert(
  arrayResult.get('users/user-b') === null,
  'JSON-array batchGet must preserve missing document as null.',
);

const ndjsonResponse = [
  JSON.stringify({
    found: {
      name: foundName,
      fields: {},
    },
  }),
  JSON.stringify({
    missing: missingName,
  }),
].join('\n');

const ndjsonClient = makeClient(ndjsonResponse);

const ndjsonResult = await ndjsonClient.batchGet(
  ['users/user-a', 'users/user-b'],
  'test-transaction',
);

assert(
  ndjsonResult.get('users/user-a')?.name === foundName,
  'NDJSON compatibility must continue resolving found documents.',
);

assert(
  ndjsonResult.get('users/user-b') === null,
  'NDJSON compatibility must continue preserving missing documents.',
);

const singleObjectClient = makeClient(
  JSON.stringify({
    found: {
      name: foundName,
      fields: {},
    },
  }),
);

const singleObjectResult = await singleObjectClient.batchGet(
  ['users/user-a'],
  'test-transaction',
);

assert(
  singleObjectResult.get('users/user-a')?.name === foundName,
  'Single JSON response object must also remain accepted.',
);

console.log(
  'FIRESTORE BATCHGET PARSER REGRESSION TEST: PASSED',
);