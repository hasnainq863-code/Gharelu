const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = String.raw`F:\servly`;
const PROJECT = 'servly-c4e80';
const SOURCE = path.join(ROOT, 'firestore.rules.proposed');
const OUTPUT_DIR = path.join(ROOT, 'production_activation_reports');

const EXPECTED_LOCAL_BYTES = 131165;
const EXPECTED_LOCAL_SHA =
  'D379D7E7CFB6EFD8911E8BD4D3C49287B30F438CA709D3821B85B5BAE955E524';

const EXPECTED_BASELINE_RULESET =
  'projects/servly-c4e80/rulesets/e1b73708-df4b-409c-aa42-62cbe895e4d8';

const EXPECTED_BASELINE_UPDATE =
  '2026-09-01T00:09:30.024732Z';

const EXPECTED_BASELINE_SOURCE_NAME =
  'firestore.rules.proposed';

const EXPECTED_BASELINE_BYTES = 130914;

const EXPECTED_BASELINE_SHA =
  'BF84B449FBB1455E4F37C1DC455A664AF67072564221752D4F88B04E47BEE89F';

const RELEASE_NAME = 'cloud.firestore';
const DETECTION_MAX_READS = 20;
const CONFIRMATION_READS = 20;
const READ_INTERVAL_MS = 3000;

const FIREBASE_LIB = path.join(
  process.env.APPDATA,
  'npm',
  'node_modules',
  'firebase-tools',
  'lib',
);

const {
  getGlobalDefaultAccount,
  setActiveAccount,
} = require(path.join(FIREBASE_LIB, 'auth.js'));

const {
  requireAuth,
} = require(path.join(FIREBASE_LIB, 'requireAuth.js'));

const {
  testRuleset,
  createRuleset,
  getRulesetContent,
  listReleases,
  updateRelease,
} = require(path.join(FIREBASE_LIB, 'gcp', 'rules.js'));

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const sha256 = (value) =>
  crypto.createHash('sha256').update(value).digest('hex').toUpperCase();

const normalize = (text) =>
  text.replace(/\r\n/g, '\n').replace(/\r/g, '\n').trim();

const normalizedSha = (text) =>
  sha256(Buffer.from(normalize(text), 'utf8'));

function fail(message) {
  throw new Error(`STOP: ${message}`);
}

function errorInfo(error) {
  return {
    status:
      error?.context?.response?.statusCode ??
      error?.status ??
      error?.statusCode ??
      null,
    apiStatus: error?.context?.body?.error?.status ?? null,
    message:
      error?.context?.body?.error?.message ??
      error?.message ??
      String(error),
    body: error?.context?.body ?? error?.body ?? null,
  };
}

async function authenticate() {
  const account = getGlobalDefaultAccount();
  if (!account) fail('No authenticated Firebase CLI account.');

  const options = { project: PROJECT };
  setActiveAccount(options, account);
  await requireAuth(options);

  return account.user?.email || 'UNKNOWN';
}

async function activeRelease() {
  const response = await listReleases(PROJECT);

  return (
    (response.releases || []).find(
      (item) =>
        item.name ===
        `projects/${PROJECT}/releases/${RELEASE_NAME}`,
    ) || null
  );
}

async function readRulesetSource(rulesetName) {
  const files = await getRulesetContent(rulesetName);

  if (!Array.isArray(files) || files.length !== 1) {
    fail(
      `Expected exactly one source file in ${rulesetName}; found ${files?.length ?? 0}.`,
    );
  }

  return files[0];
}

function exactBaselineRelease(release) {
  return (
    release?.rulesetName === EXPECTED_BASELINE_RULESET &&
    release?.updateTime === EXPECTED_BASELINE_UPDATE
  );
}

(async () => {
  console.log('============================================================');
  console.log('SERVLY PRODUCTION FIRESTORE TRADE FIX DEPLOYMENT');
  console.log('TARGET: servly-c4e80');
  console.log('THIS IS A REAL PRODUCTION RULES CHANGE.');
  console.log('============================================================');
  console.log('');

  if (PROJECT !== 'servly-c4e80') {
    fail(`Unsafe project target: ${PROJECT}`);
  }

  if (!fs.existsSync(SOURCE)) {
    fail(`Candidate source missing: ${SOURCE}`);
  }

  const localRaw = fs.readFileSync(SOURCE);
  const localText = localRaw.toString('utf8');
  const localRawSha = sha256(localRaw);
  const localNormSha = normalizedSha(localText);

  console.log('=== LOCAL CANDIDATE PREFLIGHT ===');
  console.log(`SOURCE:   ${SOURCE}`);
  console.log(`BYTES:    ${localRaw.length}`);
  console.log(`RAW SHA:  ${localRawSha}`);
  console.log(`NORM SHA: ${localNormSha}`);

  if (
    localRaw.length !== EXPECTED_LOCAL_BYTES ||
    localRawSha !== EXPECTED_LOCAL_SHA
  ) {
    fail(
      `Candidate identity drift.\nExpected ${EXPECTED_LOCAL_BYTES} bytes / ${EXPECTED_LOCAL_SHA}\nActual   ${localRaw.length} bytes / ${localRawSha}\nNO remote mutation was attempted.`,
    );
  }

  const forbidden = [
    'helper_worker_assignments',
    'HelperMovers',
    'HelperMover',
    "'helper'",
    '"helper"',
    "'mover'",
    '"mover"',
    'assignmentId',
    'normalizedAssignmentId',
    'activeAssignmentId',
    'isValidNormalizedJourneyRouteAssignmentId',
  ];

  for (const marker of forbidden) {
    if (localText.includes(marker)) {
      fail(`Obsolete V1 marker found in candidate: ${marker}`);
    }
  }

  for (const service of [
    'electrician',
    'plumber',
    'cleaner',
    'cook',
    'driver',
  ]) {
    if (
      !localText.includes(`'${service}'`) &&
      !localText.includes(`"${service}"`)
    ) {
      fail(`Protected V1 service missing from candidate: ${service}`);
    }
  }

  const requiredTradeMarkers = [
    'tradeRequestType',
    'validTradeRequestPricing',
    "v0 >= 500 && v0 <= 10000 && v0 % 100 == 0",
    "v0 >= 350 && v0 <= 1500 && v0 % 50 == 0",
    "'repair'",
    "'inspection'",
  ];

  for (const marker of requiredTradeMarkers) {
    if (!localText.includes(marker)) {
      fail(`Required trade-contract marker missing from candidate: ${marker}`);
    }
  }

  console.log('PASS: exact locally-proven five-service trade-fix candidate matched.');
  console.log('PASS: Helper/Mover/HM assignment markers are absent.');
  console.log('PASS: required Plumber/Electrician trade-contract markers are present.');

  const account = await authenticate();

  console.log('');
  console.log('=== AUTHENTICATED PRODUCTION TARGET ===');
  console.log(`ACCOUNT: ${account}`);
  console.log(`PROJECT: ${PROJECT}`);

  const before = await activeRelease();

  if (!before) {
    fail('Active production Firestore Release is unavailable.');
  }

  console.log('');
  console.log('=== AUTHORITATIVE PRODUCTION BASELINE ===');
  console.log(`RULESET: ${before.rulesetName}`);
  console.log(`UPDATED: ${before.updateTime}`);

  if (!exactBaselineRelease(before)) {
    fail(
      `Production Release drifted from the approved baseline.\nExpected ${EXPECTED_BASELINE_RULESET} | ${EXPECTED_BASELINE_UPDATE}\nActual   ${before.rulesetName} | ${before.updateTime}\nNO Ruleset creation or Release PATCH was performed.`,
    );
  }

  const baselineSource = await readRulesetSource(before.rulesetName);
  const baselineRaw = Buffer.from(baselineSource.content || '', 'utf8');
  const baselineSha = sha256(baselineRaw);

  console.log(`SOURCE:  ${baselineSource.name}`);
  console.log(`BYTES:   ${baselineRaw.length}`);
  console.log(`SHA256:  ${baselineSha}`);

  if (
    baselineSource.name !== EXPECTED_BASELINE_SOURCE_NAME ||
    baselineRaw.length !== EXPECTED_BASELINE_BYTES ||
    baselineSha !== EXPECTED_BASELINE_SHA
  ) {
    fail(
      `Production baseline source drift.\nExpected ${EXPECTED_BASELINE_SOURCE_NAME} / ${EXPECTED_BASELINE_BYTES} bytes / ${EXPECTED_BASELINE_SHA}\nActual   ${baselineSource.name} / ${baselineRaw.length} bytes / ${baselineSha}\nNO Ruleset creation or Release PATCH was performed.`,
    );
  }

  fs.mkdirSync(OUTPUT_DIR, { recursive: true });

  const stamp = new Date()
    .toISOString()
    .replace(/[-:]/g, '')
    .replace(/\.\d{3}Z$/, 'Z')
    .replace('T', '_');

  const runDir = path.join(
    OUTPUT_DIR,
    `production_deploy_${stamp}`,
  );

  fs.mkdirSync(runDir, { recursive: true });

  fs.writeFileSync(
    path.join(runDir, 'baseline_active_production.rules'),
    baselineRaw,
  );

  fs.writeFileSync(
    path.join(runDir, 'candidate_to_activate.rules'),
    localRaw,
  );

  const reportPath = path.join(
    runDir,
    'production_activation_report.json',
  );

  const report = {
    startedAt: new Date().toISOString(),
    project: PROJECT,
    account,
    approvedBaseline: {
      rulesetName: EXPECTED_BASELINE_RULESET,
      updateTime: EXPECTED_BASELINE_UPDATE,
      sourceName: baselineSource.name,
      bytes: baselineRaw.length,
      sha256: baselineSha,
    },
    candidate: {
      source: SOURCE,
      bytes: localRaw.length,
      rawSha256: localRawSha,
      normalizedSha256: localNormSha,
      createdRuleset: null,
      remoteBytes: null,
      remoteNormalizedSha256: null,
    },
    testRuleset: null,
    releaseBefore: before,
    releaseBeforePatchRecheck: null,
    mutation: {
      createRulesetAttempted: false,
      releasePatchAttempted: false,
      releasePatchCount: 0,
      retry: false,
      patchReturnedSuccess: false,
      patchResult: null,
      patchError: null,
    },
    detection: [],
    confirmation: [],
    finalRelease: null,
    classification: 'NOT_STARTED',
    firestoreDocumentWrites: false,
  };

  const persist = () =>
    fs.writeFileSync(
      reportPath,
      JSON.stringify(report, null, 2) + '\n',
      'utf8',
    );

  persist();

  console.log('');
  console.log('=== PRODUCTION TESTRULESET ===');

  let testResult;

  try {
    testResult = await testRuleset(PROJECT, [
      {
        name: 'firestore.rules.proposed',
        content: localText,
      },
    ]);
  } catch (error) {
    const info = errorInfo(error);
    report.testRuleset = {
      passed: false,
      error: info,
    };
    persist();
    console.error(JSON.stringify(info, null, 2));
    fail(
      `Production TestRuleset call failed. NO Ruleset was created and NO Release PATCH was sent. Evidence: ${reportPath}`,
    );
  }

  const issues = Array.isArray(testResult?.body?.issues)
    ? testResult.body.issues
    : [];

  const compilerErrors = issues.filter(
    (item) =>
      String(item?.severity || '').toUpperCase() === 'ERROR',
  );

  report.testRuleset = {
    status: testResult?.status ?? null,
    issues,
    compilerErrors: compilerErrors.length,
    passed:
      testResult?.status === 200 &&
      compilerErrors.length === 0,
  };

  persist();

  if (!report.testRuleset.passed) {
    fail(
      `Production TestRuleset did not return HTTP 200 with zero compiler errors. NO Ruleset was created and NO Release PATCH was sent. Evidence: ${reportPath}`,
    );
  }

  console.log(
    'PASS: production TestRuleset HTTP 200 with zero compiler errors.',
  );

  console.log('');
  console.log('=== CREATE IMMUTABLE PRODUCTION RULESET ===');
  console.log(
    'This creates a Ruleset object but does NOT activate it yet.',
  );

  report.mutation.createRulesetAttempted = true;
  persist();

  let createdRuleset;

  try {
    createdRuleset = await createRuleset(PROJECT, [
      {
        name: 'firestore.rules.proposed',
        content: localText,
      },
    ]);
  } catch (error) {
    const info = errorInfo(error);
    report.candidate.createRulesetError = info;
    report.classification =
      'PRODUCTION_RULESET_CREATE_FAILED_NO_RELEASE_PATCH';
    report.completedAt = new Date().toISOString();
    persist();
    console.error(JSON.stringify(info, null, 2));
    fail(
      `Immutable production Ruleset creation failed. NO Release PATCH was sent. Do not retry automatically. Evidence: ${reportPath}`,
    );
  }

  if (
    !/^projects\/servly-c4e80\/rulesets\/[0-9a-f-]+$/.test(
      createdRuleset || '',
    )
  ) {
    fail(
      `Unexpected created Ruleset identity: ${createdRuleset}. NO Release PATCH was sent.`,
    );
  }

  report.candidate.createdRuleset = createdRuleset;
  persist();

  console.log(`CREATED RULESET: ${createdRuleset}`);

  const createdSource = await readRulesetSource(createdRuleset);
  const createdRaw = Buffer.from(
    createdSource.content || '',
    'utf8',
  );
  const createdNormSha = normalizedSha(
    createdSource.content || '',
  );

  report.candidate.remoteSourceName =
    createdSource.name;
  report.candidate.remoteBytes = createdRaw.length;
  report.candidate.remoteNormalizedSha256 =
    createdNormSha;

  persist();

  if (
    createdSource.name !== 'firestore.rules.proposed' ||
    createdRaw.length !== localRaw.length ||
    createdNormSha !== localNormSha
  ) {
    report.classification =
      'CREATED_RULESET_SOURCE_IDENTITY_MISMATCH_NO_RELEASE_PATCH';
    report.completedAt = new Date().toISOString();
    persist();

    fail(
      `Created Ruleset source identity mismatch.\nLocal ${localRaw.length} bytes / ${localNormSha}\nRemote ${createdRaw.length} bytes / ${createdNormSha}\nNO Release PATCH was sent. Evidence: ${reportPath}`,
    );
  }

  console.log(
    'PASS: immutable production Ruleset readback matches exact candidate.',
  );

  console.log('');
  console.log(
    '=== FINAL BASELINE RECHECK BEFORE PRODUCTION PATCH ===',
  );

  const beforePatch = await activeRelease();
  report.releaseBeforePatchRecheck = beforePatch;
  persist();

  console.log(`RULESET: ${beforePatch?.rulesetName}`);
  console.log(`UPDATED: ${beforePatch?.updateTime}`);

  if (!exactBaselineRelease(beforePatch)) {
    report.classification =
      'PRODUCTION_BASELINE_DRIFT_AFTER_RULESET_CREATE_NO_RELEASE_PATCH';
    report.completedAt = new Date().toISOString();
    persist();

    fail(
      `Production Release changed after candidate creation.\nExpected ${EXPECTED_BASELINE_RULESET} | ${EXPECTED_BASELINE_UPDATE}\nActual   ${beforePatch?.rulesetName} | ${beforePatch?.updateTime}\nCandidate Ruleset exists but NO Release PATCH was sent. Evidence: ${reportPath}`,
    );
  }

  console.log('');
  console.log('============================================================');
  console.log('EXECUTING EXACTLY ONE PRODUCTION RELEASE PATCH');
  console.log(`FROM: ${EXPECTED_BASELINE_RULESET}`);
  console.log(`TO:   ${createdRuleset}`);
  console.log('PATCH ATTEMPTS: 1');
  console.log('RETRY: false');
  console.log('NO FIRESTORE DOCUMENT WRITES.');
  console.log('============================================================');

  report.mutation.releasePatchAttempted = true;
  report.mutation.releasePatchCount = 1;
  report.mutation.patchStartedAt =
    new Date().toISOString();

  try {
    report.mutation.patchResult = await updateRelease(
      PROJECT,
      createdRuleset,
      RELEASE_NAME,
    );

    report.mutation.patchReturnedSuccess = true;
    console.log('PATCH RETURNED SUCCESS.');
  } catch (error) {
    report.mutation.patchError = errorInfo(error);
    console.log('PATCH RETURNED ERROR:');
    console.log(
      JSON.stringify(report.mutation.patchError, null, 2),
    );
    console.log(
      'NO RETRY. Authoritative Release reads determine actual state.',
    );
  }

  persist();

  console.log('');
  console.log(
    '=== WAIT FOR AUTHORITATIVE PRODUCTION CANDIDATE OBSERVATION ===',
  );

  let detected = false;

  for (
    let read = 1;
    read <= DETECTION_MAX_READS;
    read += 1
  ) {
    if (read > 1) {
      await sleep(READ_INTERVAL_MS);
    }

    const observedAt = new Date().toISOString();

    try {
      const release = await activeRelease();

      const observation = {
        read,
        observedAt,
        rulesetName: release?.rulesetName ?? null,
        updateTime: release?.updateTime ?? null,
        matchesCandidate:
          release?.rulesetName === createdRuleset,
        error: null,
      };

      report.detection.push(observation);

      console.log(
        `DETECT ${read}/${DETECTION_MAX_READS}: ${observation.rulesetName} | ${observation.updateTime} | ${observation.matchesCandidate ? 'CANDIDATE' : 'NOT-CANDIDATE'}`,
      );

      if (observation.matchesCandidate) {
        detected = true;
        report.firstCandidateObservation =
          observation;
        persist();
        break;
      }
    } catch (error) {
      const info = errorInfo(error);

      report.detection.push({
        read,
        observedAt,
        rulesetName: null,
        updateTime: null,
        matchesCandidate: false,
        error: info,
      });

      console.log(
        `DETECT ${read}/${DETECTION_MAX_READS}: READ ERROR`,
      );
    }

    persist();
  }

  if (!detected) {
    try {
      report.finalRelease = await activeRelease();
    } catch (error) {
      report.finalReadError = errorInfo(error);
    }

    if (
      report.finalRelease &&
      exactBaselineRelease(report.finalRelease)
    ) {
      report.classification =
        'PRODUCTION_ACTIVATION_NOT_APPLIED_BASELINE_STILL_ACTIVE';
    } else if (!report.finalRelease) {
      report.classification =
        'PRODUCTION_ACTIVATION_FINAL_READ_UNAVAILABLE';
    } else {
      report.classification =
        'PRODUCTION_ACTIVATION_AMBIGUOUS_OTHER_RELEASE_STATE';
    }

    report.completedAt = new Date().toISOString();
    persist();

    console.log('');
    console.log(
      '=== PRODUCTION ACTIVATION FAILED AUTHORITATIVE GATE ===',
    );
    console.log(
      `CLASSIFICATION: ${report.classification}`,
    );
    console.log(
      `FINAL RULESET: ${report.finalRelease?.rulesetName || 'UNAVAILABLE'}`,
    );
    console.log(`REPORT: ${reportPath}`);
    console.log('NO RETRY WAS PERFORMED.');
    console.log(
      `ROLLBACK BASELINE REMAINS AVAILABLE: ${EXPECTED_BASELINE_RULESET}`,
    );

    process.exitCode = 2;
    return;
  }

  console.log('');
  console.log(
    '=== MANDATORY 20/20 AUTHORITATIVE PRODUCTION CONFIRMATION ===',
  );

  let confirmationPassed = true;

  for (
    let read = 1;
    read <= CONFIRMATION_READS;
    read += 1
  ) {
    if (read > 1) {
      await sleep(READ_INTERVAL_MS);
    }

    const observedAt = new Date().toISOString();

    try {
      const release = await activeRelease();
      const matches =
        release?.rulesetName === createdRuleset;

      report.confirmation.push({
        read,
        observedAt,
        rulesetName: release?.rulesetName ?? null,
        updateTime: release?.updateTime ?? null,
        matchesCandidate: matches,
        error: null,
      });

      console.log(
        `READ ${read}/20: ${release?.rulesetName} | ${release?.updateTime} | ${matches ? 'PASS' : 'FAIL'}`,
      );

      if (!matches) {
        confirmationPassed = false;
      }
    } catch (error) {
      const info = errorInfo(error);
      confirmationPassed = false;

      report.confirmation.push({
        read,
        observedAt,
        rulesetName: null,
        updateTime: null,
        matchesCandidate: false,
        error: info,
      });

      console.log(`READ ${read}/20: ERROR | FAIL`);
    }

    persist();
  }

  try {
    report.finalRelease = await activeRelease();
  } catch (error) {
    report.finalReadError = errorInfo(error);
    confirmationPassed = false;
  }

  const all20 =
    report.confirmation.length === CONFIRMATION_READS &&
    report.confirmation.every(
      (item) =>
        item.error === null &&
        item.matchesCandidate === true &&
        item.rulesetName === createdRuleset,
    );

  const finalExact =
    report.finalRelease?.rulesetName ===
    createdRuleset;

  if (
    confirmationPassed &&
    all20 &&
    finalExact
  ) {
    report.classification =
      'PRODUCTION_ACTIVATION_PASS_20_OF_20';
  } else {
    report.classification =
      'PRODUCTION_ACTIVATION_FAILED_20_OF_20_CONFIRMATION';
  }

  report.completedAt = new Date().toISOString();
  persist();

  console.log('');
  console.log(
    '=== FINAL AUTHORITATIVE PRODUCTION RELEASE ===',
  );

  if (report.finalRelease) {
    console.log(
      `RULESET: ${report.finalRelease.rulesetName}`,
    );
    console.log(
      `UPDATED: ${report.finalRelease.updateTime}`,
    );
  } else {
    console.log('FINAL RELEASE READ FAILED.');
  }

  console.log('');
  console.log(
    '=== PRODUCTION ACTIVATION SUMMARY ===',
  );
  console.log(
    `CLASSIFICATION: ${report.classification}`,
  );
  console.log(
    `CREATED RULESET: ${createdRuleset}`,
  );
  console.log(
    `PATCH RETURNED SUCCESS: ${report.mutation.patchReturnedSuccess}`,
  );
  console.log(
    `AUTHORITATIVE CONFIRMATION: ${all20 ? '20/20' : 'FAILED'}`,
  );
  console.log(
    `FINAL RULESET MATCH: ${finalExact}`,
  );
  console.log('PATCH ATTEMPTS: 1');
  console.log('RETRY: false');
  console.log(
    `ROLLBACK RULESET PRESERVED: ${EXPECTED_BASELINE_RULESET}`,
  );
  console.log(
    'FIRESTORE DOCUMENT WRITES: none',
  );
  console.log(`REPORT: ${reportPath}`);

  if (
    report.classification !==
    'PRODUCTION_ACTIVATION_PASS_20_OF_20'
  ) {
    process.exitCode = 3;
  }
})().catch((error) => {
  console.error('');
  console.error('FATAL:');
  console.error(error?.stack || error);
  process.exit(1);
});
