"use strict";

const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const ROOT = String.raw`F:\servly`;
const sha256 = (data) => crypto.createHash("sha256").update(data).digest("hex").toUpperCase();
const normalize = (text) => text.replace(/\r\n/g, "\n").replace(/\r/g, "\n").trim();
const normalizedSha = (text) => sha256(Buffer.from(normalize(text), "utf8"));

function fail(message) {
  throw new Error(`STOP: ${message}`);
}

const configPath = process.argv[2];
if (!configPath) fail("pass a harness config JSON path");
const config = JSON.parse(fs.readFileSync(configPath, "utf8"));
for (const field of ["label", "source", "bytes", "rawSha256", "normalizedSha256", "outputDirectory", "tests"]) {
  if (config[field] === undefined) fail(`config missing ${field}`);
}
if (!path.isAbsolute(config.source) || !path.isAbsolute(config.outputDirectory)) {
  fail("source and outputDirectory must be absolute");
}
const allowedReportsRoot = path.resolve(ROOT, "reports");
const resolvedOutput = path.resolve(config.outputDirectory);
if (!(resolvedOutput === allowedReportsRoot || resolvedOutput.startsWith(`${allowedReportsRoot}${path.sep}`))) {
  fail(`output must stay under ${allowedReportsRoot}`);
}
const raw = fs.readFileSync(config.source);
const text = raw.toString("utf8");
const identity = {
  bytes: raw.length,
  rawSha256: sha256(raw),
  normalizedSha256: normalizedSha(text),
};
if (identity.bytes !== config.bytes || identity.rawSha256 !== config.rawSha256 ||
    identity.normalizedSha256 !== config.normalizedSha256) {
  fail(`candidate identity drift: ${JSON.stringify(identity)}`);
}

fs.mkdirSync(resolvedOutput, { recursive: true });
const allowedGeneratedTestsRoot = path.resolve(ROOT, "security-tests", "generated-candidate-tests");
const testOutput = config.generatedTestDirectory
  ? path.resolve(config.generatedTestDirectory)
  : path.join(resolvedOutput, "security-tests");
if (config.generatedTestDirectory &&
    !(testOutput === allowedGeneratedTestsRoot || testOutput.startsWith(`${allowedGeneratedTestsRoot}${path.sep}`))) {
  fail(`generatedTestDirectory must stay under ${allowedGeneratedTestsRoot}`);
}
fs.mkdirSync(testOutput, { recursive: true });
fs.writeFileSync(path.join(resolvedOutput, "firestore.rules.proposed"), raw);
fs.writeFileSync(path.join(resolvedOutput, "firebase.json"), `${JSON.stringify({
  firestore: { rules: "firestore.rules.proposed" },
  emulators: {
    firestore: { host: "127.0.0.1", port: Number(config.port || 8080) },
    ui: { enabled: false },
  },
}, null, 2)}\n`, "utf8");

const copiedTests = [];
for (const test of config.tests) {
  if (!/^[A-Za-z0-9_.-]+\.mjs$/.test(test)) fail(`unsafe test name: ${test}`);
  const sourceTest = path.join(ROOT, "security-tests", test);
  if (!fs.existsSync(sourceTest)) fail(`test missing: ${sourceTest}`);
  const targetTest = path.join(testOutput, test);
  let testText = fs.readFileSync(sourceTest, "utf8");
  const candidateLiteral = config.source.replace(/`/g, "\\`");
  testText = testText.replace(
    /fs\.readFileSync\(\s*path\.join\(\s*root\s*,\s*['"]firestore\.rules\.proposed['"]\s*\)\s*,\s*['"]utf8['"]\s*\)/g,
    `fs.readFileSync(String.raw\`${candidateLiteral}\`, 'utf8')`,
  );
  fs.writeFileSync(targetTest, testText, "utf8");
  copiedTests.push({
    name: test,
    source: sourceTest,
    target: targetTest,
    rawSha256: sha256(fs.readFileSync(targetTest)),
  });
}

const manifest = {
  schemaVersion: 1,
  generatedAt: new Date().toISOString(),
  label: config.label,
  source: config.source,
  candidateIdentity: identity,
  outputDirectory: resolvedOutput,
  generatedTestDirectory: testOutput,
  rulesCopy: path.join(resolvedOutput, "firestore.rules.proposed"),
  firebaseConfig: path.join(resolvedOutput, "firebase.json"),
  port: Number(config.port || 8080),
  copiedTests,
  firebaseCalls: 0,
};
fs.writeFileSync(path.join(resolvedOutput, "harness_manifest.json"),
  `${JSON.stringify(manifest, null, 2)}\n`, "utf8");
console.log(JSON.stringify(manifest, null, 2));
