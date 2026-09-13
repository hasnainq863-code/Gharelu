import assert from 'node:assert/strict';

import {
  buildMigrationPlan,
  MigrationRefusal,
} from '../scripts/legacy_uid_migration_audit.mjs';

const sourceUid = 'legacy-firebase-uid';
const targetUid = 'supabase-uuid';

function inventory(overrides = {}) {
  return {
    supabaseUsers: [
      {
        id: targetUid,
        phone: '+92 300 1234567',
        encrypted_password: 'must-never-appear-in-plan',
      },
    ],
    firestore: {
      users: {
        [sourceUid]: {
          uid: sourceUid,
          phoneNumber: '03001234567',
          role: 'worker',
          passwordHash: 'must-never-appear-in-plan',
        },
      },
      worker_verifications: {
        [sourceUid]: {
          workerId: sourceUid,
          cnicStoragePath: 'private/path',
        },
      },
      worker_public_profiles: {
        [sourceUid]: {
          workerId: sourceUid,
          verificationStatus: 'approved',
        },
      },
      active_booking_guards: {
        [sourceUid]: {
          customerId: sourceUid,
          bookingId: null,
        },
      },
      active_job_guards: {
        [sourceUid]: {
          workerId: sourceUid,
          bookingId: null,
        },
      },
      bookings: {
        'completed-booking': {
          id: 'completed-booking',
          customerId: sourceUid,
          selectedWorkerId: 'another-worker',
          acceptedOfferId: `completed-booking_${sourceUid}`,
          status: 'completed',
        },
      },
      offers: {
        [`completed-booking_${sourceUid}`]: {
          id: `completed-booking_${sourceUid}`,
          bookingId: 'completed-booking',
          workerId: sourceUid,
          status: 'completed',
        },
      },
      reviews: {
        'completed-booking': {
          id: 'completed-booking',
          customerId: sourceUid,
          workerId: 'another-worker',
        },
      },
      notifications: {
        [`completed-booking_serviceCompleted_${sourceUid}`]: {
          recipientId: sourceUid,
          senderId: 'another-worker',
        },
      },
      ...overrides,
    },
  };
}

function expectRefusal(code, callback) {
  assert.throws(
    callback,
    (error) => error instanceof MigrationRefusal && error.code === code,
  );
}

const plan = buildMigrationPlan(inventory(), { sourceUid, targetUid });
const repeatedPlan = buildMigrationPlan(inventory(), { sourceUid, targetUid });

assert.deepEqual(plan, repeatedPlan, 'dry-run output must be deterministic and idempotent');
assert.equal(plan.mode, 'dry-run-only');
assert.equal(plan.executionSupportedByThisTool, false);
assert.equal(plan.identityProof.activeCommitments, 0);
assert.ok(
  plan.documentMoves.some(
    (move) =>
      move.collection === 'users' &&
      move.fromDocumentId === sourceUid &&
      move.toDocumentId === targetUid,
  ),
  'base user document is planned for an exact UID move',
);
assert.ok(
  plan.documentMoves.some(
    (move) =>
      move.collection === 'offers' &&
      move.fromDocumentId === `completed-booking_${sourceUid}` &&
      move.toDocumentId === `completed-booking_${targetUid}`,
  ),
  'deterministic offer document ID is planned for a safe rename',
);
assert.ok(
  plan.uidReferenceUpdates.includes('bookings/completed-booking.customerId') &&
    plan.uidReferenceUpdates.includes('reviews/completed-booking.customerId') &&
    plan.uidReferenceUpdates.includes(
      `notifications/completed-booking_serviceCompleted_${sourceUid}.recipientId`,
    ),
  'booking, review, and notification ownership references are inventoried',
);
assert.deepEqual(plan.offerReferenceUpdates, [
  {
    fieldPath: 'bookings/completed-booking.acceptedOfferId',
    from: `completed-booking_${sourceUid}`,
    to: `completed-booking_${targetUid}`,
  },
  {
    fieldPath: `offers/completed-booking_${sourceUid}.id`,
    from: `completed-booking_${sourceUid}`,
    to: `completed-booking_${targetUid}`,
  },
]);
assert.ok(
  plan.stableCompositeDocumentIds.includes(
    `notifications/completed-booking_serviceCompleted_${sourceUid}`,
  ),
  'historical notification event IDs remain stable while their ownership field changes',
);
const serialized = JSON.stringify(plan);
assert.ok(!serialized.includes('must-never-appear-in-plan'));
assert.ok(!serialized.includes('passwordHash'));
assert.ok(!serialized.includes('encrypted_password'));

expectRefusal('ACTIVE_COMMITMENT', () =>
  buildMigrationPlan(
    inventory({
      active_job_guards: {
        [sourceUid]: { workerId: sourceUid, bookingId: 'active-booking' },
      },
    }),
    { sourceUid, targetUid },
  ),
);

expectRefusal('AMBIGUOUS_PHONE', () => {
  const duplicate = inventory();
  duplicate.firestore.users['another-profile'] = {
    uid: 'another-profile',
    phoneNumber: '+923001234567',
  };
  buildMigrationPlan(duplicate, { sourceUid, targetUid });
});

expectRefusal('TARGET_COLLISION', () => {
  const collision = inventory();
  collision.firestore.users[targetUid] = {
    uid: targetUid,
    phoneNumber: '+923001234567',
  };
  buildMigrationPlan(collision, { sourceUid, targetUid });
});

expectRefusal('AMBIGUOUS_REFERENCE', () => {
  const ambiguous = inventory();
  ambiguous.firestore.misc = {
    record: { legacyOwner: sourceUid },
  };
  buildMigrationPlan(ambiguous, { sourceUid, targetUid });
});

console.log('LEGACY UID MIGRATION TOOL: PASSED (deterministic plan + 4 refusal classes)');
