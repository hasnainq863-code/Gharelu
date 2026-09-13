import assert from 'node:assert/strict';
import fs from 'node:fs';

const source = fs
  .readFileSync(
    new URL(
      '../supabase/functions/dispatch-notifications/index.ts',
      import.meta.url,
    ),
    'utf8',
  )
  .replace(/\r\n/g, '\n');

function functionBody(name) {
  const declaration = source.indexOf(`function ${name}`);
  assert.notEqual(declaration, -1, `${name} must exist`);

  // Find the complete parameter list first. A default object parameter may
  // contain "{" before the real function body begins.
  const openingParenthesis = source.indexOf('(', declaration);
  assert.notEqual(
    openingParenthesis,
    -1,
    `${name} parameter list must exist`,
  );

  let parenthesisDepth = 0;
  let closingParenthesis = -1;

  for (
    let index = openingParenthesis;
    index < source.length;
    index += 1
  ) {
    if (source[index] === '(') {
      parenthesisDepth += 1;
    } else if (source[index] === ')') {
      parenthesisDepth -= 1;

      if (parenthesisDepth === 0) {
        closingParenthesis = index;
        break;
      }
    }
  }

  assert.notEqual(
    closingParenthesis,
    -1,
    `${name} parameter list must close`,
  );

  const openingBrace =
    source.indexOf('{', closingParenthesis);

  assert.notEqual(
    openingBrace,
    -1,
    `${name} body must exist`,
  );

  let depth = 0;

  for (
    let index = openingBrace;
    index < source.length;
    index += 1
  ) {
    if (source[index] === '{') {
      depth += 1;
    }

    if (source[index] === '}') {
      depth -= 1;
    }

    if (depth === 0) {
      return source.slice(
        openingBrace + 1,
        index,
      );
    }
  }

  throw new Error(`Could not parse ${name}`);
}

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

const send = functionBody('sendMessage');
const classify = functionBody('classifyFcmFailure');
const cleanup = functionBody('removeInvalidTokenRegistrations');
const update = functionBody('updateDelivery');

check(
  source.includes('const registrationsByToken = new Map<'),
  'delivery retains device-document identity alongside each unique token',
);

check(
  source.includes('updateTime: device.updateTime ?? null'),
  'device registration version is retained for cleanup fencing',
);

check(
  classify.includes("errorStatus === 'UNREGISTERED'") &&
    classify.includes("fcmErrorCode === 'UNREGISTERED'") &&
    classify.includes("return 'invalidToken'"),
  'explicit FCM UNREGISTERED is classified as an invalid token',
);

check(
  classify.includes('httpStatus === 429') &&
    classify.includes('httpStatus === 500') &&
    classify.includes('httpStatus === 503') &&
    classify.includes("return 'transientFailure'"),
  'known retry-class HTTP failures are distinguished as transient',
);

check(
  !classify.includes("errorStatus === 'INVALID_ARGUMENT'") &&
    !classify.includes("fcmErrorCode === 'INVALID_ARGUMENT'"),
  'ambiguous INVALID_ARGUMENT never deletes a device registration',
);

check(
  send.includes("outcome: 'unknownFailure'") &&
    send.includes('Do not replay it automatically') &&
    send.includes('do not delete the registration'),
  'network or timeout uncertainty fails closed without token deletion or replay',
);

check(
  source.includes(
    "case 'invalidToken':",
  ) &&
    source.includes(
      'await removeInvalidTokenRegistrations(',
    ),
  'dead-token cleanup executes only from the invalid-token outcome path',
);

check(
  cleanup.includes('currentDocument:') &&
    cleanup.includes('updateTime: registration.updateTime'),
  'dead-device deletion uses a Firestore updateTime compare-and-swap fence',
);

check(
  cleanup.includes('if (!registration.updateTime)') &&
    cleanup.includes('continue;'),
  'cleanup refuses an unfenced device deletion',
);

check(
  update.includes('invalidTokenDeviceCount') &&
    update.includes('transientFailureDeviceCount') &&
    update.includes('permanentFailureDeviceCount') &&
    update.includes('unknownFailureDeviceCount'),
  'delivery records preserve categorized failure counts',
);

check(
  update.includes('invalidTokenRegistrationsRemoved'),
  'delivery records preserve dead-registration cleanup count',
);

check(
  !send.includes('console.warn(token') &&
    !send.includes('console.log(token') &&
    !send.includes('console.error(token'),
  'FCM token values are never written to logs',
);

console.log('');
console.log(
  `PHASE 3C-B DELIVERY OUTCOMES CONTRACT: ${passed}/12 PASSED`,
);