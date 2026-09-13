import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ACTIVE_BOOKING_STATUSES = new Set([
  'searching',
  'workerSelected',
  'workerArriving',
  'arrived',
  'inProgress',
]);

const UID_REFERENCE_FIELDS = new Set([
  'uid',
  'userId',
  'customerId',
  'workerId',
  'selectedWorkerId',
  'recipientId',
  'senderId',
  'adminId',
  'createdBy',
  'reviewedBy',
  'verificationReviewedBy',
  'targetId',
  'ownerId',
  'actorId',
  'participantId',
  'customerIds',
  'workerIds',
  'userIds',
  'participantIds',
  'recipientIds',
  'readBy',
  'members',
]);

const OFFER_REFERENCE_FIELDS = new Set([
  'id',
  'acceptedOfferId',
  'offerId',
]);

export class MigrationRefusal extends Error {
  constructor(code, message) {
    super(message);
    this.name = 'MigrationRefusal';
    this.code = code;
  }
}

function refuse(code, message) {
  throw new MigrationRefusal(code, message);
}

function isRecord(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function documents(firestore, collectionName) {
  const collection = firestore[collectionName];
  return isRecord(collection) ? collection : {};
}

function normalizePhone(value) {
  if (typeof value !== 'string') return null;
  const digits = value.replace(/\D/g, '');
  if (digits.length === 11 && digits.startsWith('0')) {
    return `92${digits.slice(1)}`;
  }
  if (digits.length === 10 && digits.startsWith('3')) {
    return `92${digits}`;
  }
  if (digits.length < 10 || digits.length > 15) return null;
  return digits;
}

function profilePhone(profile) {
  if (!isRecord(profile)) return null;
  return normalizePhone(profile.phoneNumber ?? profile.phone);
}

function activeGuardBookingId(firestore, collectionName, uid) {
  const guard = documents(firestore, collectionName)[uid];
  if (!isRecord(guard)) return null;
  return typeof guard.bookingId === 'string' && guard.bookingId.trim()
    ? guard.bookingId.trim()
    : null;
}

function assertNoActiveCommitment(firestore, sourceUid, targetUid) {
  for (const uid of [sourceUid, targetUid]) {
    for (const collectionName of [
      'active_booking_guards',
      'active_job_guards',
    ]) {
      if (activeGuardBookingId(firestore, collectionName, uid)) {
        refuse(
          'ACTIVE_COMMITMENT',
          `Identity ${uid} has a nonempty ${collectionName} document. Complete or cancel the commitment before planning migration.`,
        );
      }
    }
  }

  for (const [bookingId, booking] of Object.entries(documents(firestore, 'bookings'))) {
    if (!isRecord(booking) || !ACTIVE_BOOKING_STATUSES.has(booking.status)) {
      continue;
    }
    if (
      booking.customerId === sourceUid ||
      booking.customerId === targetUid ||
      booking.selectedWorkerId === sourceUid ||
      booking.selectedWorkerId === targetUid
    ) {
      refuse(
        'ACTIVE_COMMITMENT',
        `Booking ${bookingId} is still active for the source or target identity.`,
      );
    }
  }
}

function collectExactReferences(
  value,
  expectedValue,
  location,
  allowedFields,
  results,
  owningField = null,
) {
  if (typeof value === 'string') {
    if (value !== expectedValue) return;
    if (!owningField || !allowedFields.has(owningField)) {
      refuse(
        'AMBIGUOUS_REFERENCE',
        `Unclassified identity reference at ${location}. Add an explicit field classification before migration.`,
      );
    }
    results.push(location);
    return;
  }

  if (Array.isArray(value)) {
    value.forEach((item, index) => {
      collectExactReferences(
        item,
        expectedValue,
        `${location}[${index}]`,
        allowedFields,
        results,
        owningField,
      );
    });
    return;
  }

  if (!isRecord(value)) return;
  for (const [field, child] of Object.entries(value)) {
    collectExactReferences(
      child,
      expectedValue,
      `${location}.${field}`,
      allowedFields,
      results,
      field,
    );
  }
}

function assertTargetDocumentFree(firestore, collectionName, targetDocumentId) {
  if (Object.hasOwn(documents(firestore, collectionName), targetDocumentId)) {
    refuse(
      'TARGET_COLLISION',
      `Target document ${collectionName}/${targetDocumentId} already exists.`,
    );
  }
}

export function buildMigrationPlan(inventory, options) {
  if (!isRecord(inventory) || !isRecord(inventory.firestore)) {
    refuse('INVALID_INVENTORY', 'Inventory must contain a Firestore collection map.');
  }

  const sourceUid = options?.sourceUid?.trim();
  const targetUid = options?.targetUid?.trim();
  if (!sourceUid || !targetUid || sourceUid === targetUid) {
    refuse('INVALID_UIDS', 'Source and target UIDs must be distinct nonempty strings.');
  }

  const firestore = inventory.firestore;
  const users = documents(firestore, 'users');
  const sourceProfile = users[sourceUid];
  if (!isRecord(sourceProfile)) {
    refuse('SOURCE_MISSING', 'The source Firestore user profile does not exist.');
  }
  if (Object.hasOwn(users, targetUid)) {
    refuse('TARGET_COLLISION', 'The target Firestore user profile already exists.');
  }
  if (
    sourceProfile.uid !== undefined &&
    sourceProfile.uid !== null &&
    sourceProfile.uid !== sourceUid
  ) {
    refuse('SOURCE_UID_MISMATCH', 'The source profile uid field disagrees with its document ID.');
  }

  const supabaseUsers = Array.isArray(inventory.supabaseUsers)
    ? inventory.supabaseUsers.filter(isRecord)
    : [];
  const targetAccounts = supabaseUsers.filter((user) => user.id === targetUid);
  if (targetAccounts.length !== 1) {
    refuse(
      'TARGET_AUTH_AMBIGUOUS',
      'The inventory must contain exactly one Supabase auth account for the target UID.',
    );
  }

  const sourcePhone = profilePhone(sourceProfile);
  const targetPhone = normalizePhone(targetAccounts[0].phone);
  if (!sourcePhone || !targetPhone || sourcePhone !== targetPhone) {
    refuse(
      'PHONE_MISMATCH',
      'Source Firestore profile and target Supabase account must have the same valid normalized phone.',
    );
  }

  const samePhoneProfiles = Object.entries(users).filter(
    ([, profile]) => profilePhone(profile) === targetPhone,
  );
  if (
    samePhoneProfiles.length !== 1 ||
    samePhoneProfiles[0][0] !== sourceUid
  ) {
    refuse(
      'AMBIGUOUS_PHONE',
      'More than one Firestore profile matches the target phone.',
    );
  }

  assertNoActiveCommitment(firestore, sourceUid, targetUid);

  const documentMoves = [];
  const stableCompositeDocumentIds = [];
  const uidReferenceUpdates = [];
  const offerReferenceUpdates = [];
  const offerIdMap = new Map();

  for (const [collectionName, collectionValue] of Object.entries(firestore)) {
    if (!isRecord(collectionValue)) {
      refuse('INVALID_INVENTORY', `Collection ${collectionName} is not a document map.`);
    }

    for (const documentId of Object.keys(collectionValue)) {
      if (documentId === sourceUid) {
        assertTargetDocumentFree(firestore, collectionName, targetUid);
        documentMoves.push({
          collection: collectionName,
          fromDocumentId: sourceUid,
          toDocumentId: targetUid,
          transform: 'replaceExactUidReferences',
        });
        continue;
      }

      if (collectionName === 'offers' && documentId.endsWith(`_${sourceUid}`)) {
        const targetDocumentId = `${documentId.slice(0, -sourceUid.length)}${targetUid}`;
        assertTargetDocumentFree(firestore, collectionName, targetDocumentId);
        offerIdMap.set(documentId, targetDocumentId);
        documentMoves.push({
          collection: collectionName,
          fromDocumentId: documentId,
          toDocumentId: targetDocumentId,
          transform: 'replaceExactUidReferencesAndDocumentId',
        });
        continue;
      }

      if (documentId.includes(sourceUid)) {
        stableCompositeDocumentIds.push(`${collectionName}/${documentId}`);
      }
    }
  }

  for (const [collectionName, collectionValue] of Object.entries(firestore)) {
    for (const [documentId, data] of Object.entries(collectionValue)) {
      collectExactReferences(
        data,
        sourceUid,
        `${collectionName}/${documentId}`,
        UID_REFERENCE_FIELDS,
        uidReferenceUpdates,
      );
      for (const [oldOfferId, newOfferId] of offerIdMap) {
        const locations = [];
        collectExactReferences(
          data,
          oldOfferId,
          `${collectionName}/${documentId}`,
          OFFER_REFERENCE_FIELDS,
          locations,
        );
        locations.forEach((fieldPath) => {
          offerReferenceUpdates.push({ fieldPath, from: oldOfferId, to: newOfferId });
        });
      }
    }
  }

  documentMoves.sort((left, right) =>
    `${left.collection}/${left.fromDocumentId}`.localeCompare(
      `${right.collection}/${right.fromDocumentId}`,
    ),
  );
  uidReferenceUpdates.sort();
  offerReferenceUpdates.sort((left, right) => left.fieldPath.localeCompare(right.fieldPath));
  stableCompositeDocumentIds.sort();

  return {
    schemaVersion: 1,
    mode: 'dry-run-only',
    sourceUid,
    targetUid,
    identityProof: {
      normalizedPhoneMatches: true,
      uniqueSourceProfileForPhone: true,
      exactTargetSupabaseAccountCount: 1,
      activeCommitments: 0,
    },
    documentMoves,
    uidReferenceUpdates,
    offerReferenceUpdates,
    stableCompositeDocumentIds,
    executionPreconditions: [
      'Create and verify a fresh Firestore export before any write.',
      'Freeze writes for the source and target identities during execution.',
      'Re-read every source and target document and refuse any precondition drift.',
      'Apply copies and reference updates before deleting any source document.',
      'Verify booking, review, offer, notification, and worker-profile counts.',
      'Delete source documents only after an independently reviewed verification report.',
    ],
    rollback: [
      'Stop writes immediately if any verification count differs.',
      'Restore touched documents from the pre-migration export.',
      'Reverse target UID references to the source UID using the recorded field paths.',
      'Restore renamed offer documents and acceptedOfferId references together.',
      'Keep both auth accounts disabled until source ownership is fully restored.',
    ],
    executionSupportedByThisTool: false,
  };
}

function parseArguments(argv) {
  const result = {};
  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index];
    if (argument === '--apply') {
      refuse(
        'APPLY_UNSUPPORTED',
        'This repository tool intentionally supports dry-run planning only.',
      );
    }
    if (['--input', '--source-uid', '--target-uid', '--output'].includes(argument)) {
      const value = argv[index + 1];
      if (!value || value.startsWith('--')) {
        refuse('INVALID_ARGUMENTS', `Missing value for ${argument}.`);
      }
      result[argument.slice(2)] = value;
      index += 1;
      continue;
    }
    refuse('INVALID_ARGUMENTS', `Unknown argument: ${argument}`);
  }
  return result;
}

function usage() {
  return [
    'Usage:',
    '  node scripts/legacy_uid_migration_audit.mjs --input <inventory.json> --source-uid <legacyUid> --target-uid <supabaseUid> [--output <plan.json>]',
    '',
    'This command is dry-run-only and never connects to Firebase or Supabase.',
  ].join('\n');
}

async function main() {
  const args = parseArguments(process.argv.slice(2));
  if (!args.input || !args['source-uid'] || !args['target-uid']) {
    refuse('INVALID_ARGUMENTS', usage());
  }

  const inputPath = path.resolve(args.input);
  const inventory = JSON.parse(fs.readFileSync(inputPath, 'utf8'));
  const plan = buildMigrationPlan(inventory, {
    sourceUid: args['source-uid'],
    targetUid: args['target-uid'],
  });
  const serialized = `${JSON.stringify(plan, null, 2)}\n`;

  if (args.output) {
    const outputPath = path.resolve(args.output);
    if (outputPath === inputPath) {
      refuse('INVALID_ARGUMENTS', 'Output path must not overwrite the inventory.');
    }
    fs.writeFileSync(outputPath, serialized, { flag: 'wx' });
    process.stdout.write(`Dry-run plan written to ${outputPath}\n`);
    return;
  }

  process.stdout.write(serialized);
}

const isDirectRun =
  process.argv[1] &&
  path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (isDirectRun) {
  main().catch((error) => {
    if (error instanceof MigrationRefusal) {
      process.stderr.write(`REFUSED [${error.code}]: ${error.message}\n`);
      process.exitCode = 2;
      return;
    }
    process.stderr.write('REFUSED [UNEXPECTED]: migration inventory could not be processed.\n');
    process.exitCode = 1;
  });
}
