import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const directory = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(directory, '..');
const excludedDirectories = new Set([
  '.git',
  '.dart_tool',
  '.firebase',
  'build',
  'node_modules',
]);
const findings = new Map();

function add(severity, type, file) {
  const relativePath = path.relative(root, file).replaceAll('\\', '/');
  findings.set(`${severity}|${type}|${relativePath}`, {
    severity,
    type,
    path: relativePath,
  });
}

function collect(current, output) {
  for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
    if (entry.isDirectory() && excludedDirectories.has(entry.name)) continue;
    const fullPath = path.join(current, entry.name);
    if (entry.isDirectory()) collect(fullPath, output);
    else output.push(fullPath);
  }
}

function isPlaceholder(value) {
  const normalized = value.trim().replace(/^['"]|['"]$/g, '');
  return (
    normalized === '' ||
    /^env\([A-Z0-9_]+\)$/i.test(normalized) ||
    /^(?:changeme|example|placeholder|your[_ -]|<.*>|x{4,}|0{8,})/i.test(
      normalized
    )
  );
}

const files = [];
collect(root, files);

for (const file of files) {
  const basename = path.basename(file);
  const lower = basename.toLowerCase();
  const extension = path.extname(lower);

  if (
    lower === 'key.properties' ||
    ['.jks', '.keystore', '.p8', '.p12', '.mobileprovision'].includes(extension)
  ) {
    add('BLOCKER', 'signing or platform private-credential artifact', file);
  }

  if (/^\.env(?:\.|$)/i.test(basename)) {
    add('REVIEW', 'environment configuration file', file);
  }

  if (lower === 'google-services.json' || lower === 'googleservice-info.plist') {
    add('INFO', 'client-distributed Firebase application configuration', file);
  }
  if (file.replaceAll('\\', '/').endsWith('/lib/firebase_options.dart')) {
    add('INFO', 'client-distributed Firebase application configuration', file);
  }

  let text;
  try {
    const stat = fs.statSync(file);
    if (stat.size > 2 * 1024 * 1024) continue;
    text = fs.readFileSync(file, 'utf8');
  } catch {
    continue;
  }

  const privateKeyBlock =
    /-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----[\\s\\\\n]+[A-Za-z0-9+/=\\\\n\\r]{64,}[\\s\\\\n]+-----END (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/;
  if (privateKeyBlock.test(text)) {
    add('BLOCKER', 'embedded private key material', file);
  }
  if (
    /"type"\s*:\s*"service_account"/.test(text) ||
    /"private_key"\s*:\s*"[^"\r\n]+"/.test(text)
  ) {
    add('BLOCKER', 'Firebase/Google service-account credential', file);
  }
  if (
    /(?:SUPABASE_SERVICE_ROLE_KEY|FIREBASE_PRIVATE_KEY|SERVLY_CRON_SECRET)\s*[:=]\s*['"][^'"\r\n]{20,}['"]/.test(
      text
    )
  ) {
    add('BLOCKER', 'hard-coded server secret', file);
  }
  if (
    /(?:sk-(?:proj-)?[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9_]{16,}|AKIA[A-Z0-9]{16})/.test(
      text
    )
  ) {
    add('BLOCKER', 'recognized private credential token', file);
  }
  if (/\[auth\.sms\.test_otp\]/.test(text)) {
    add('REVIEW', 'local SMS test-OTP fixture', file);
  }

  if (/^\.env(?:\.|$)/i.test(basename)) {
    for (const rawLine of text.split(/\r?\n/)) {
      const line = rawLine.trim();
      if (line === '' || line.startsWith('#')) continue;
      const separator = line.indexOf('=');
      if (separator <= 0) continue;
      const name = line.slice(0, separator).trim();
      const value = line.slice(separator + 1).trim();
      if (isPlaceholder(value)) continue;
      if (/(?:SERVICE_ROLE|PRIVATE|PASSWORD|SECRET|TOKEN|SIGNING)/i.test(name)) {
        add('BLOCKER', 'non-placeholder private environment assignment', file);
      } else if (/(?:API_KEY|ANON_KEY|PUBLISHABLE_KEY|PROJECT|URL)/i.test(name)) {
        add('REVIEW', 'non-placeholder client/environment configuration', file);
      }
    }
  }
}

let trackedFiles = null;
try {
  trackedFiles = new Set(
    execFileSync('git', ['ls-files', '-z'], { cwd: root, encoding: 'utf8' })
      .split('\0')
      .filter(Boolean)
      .map((entry) => entry.replaceAll('\\', '/'))
  );
} catch {
  // Without Git metadata, private material remains conservatively BLOCKER.
}
if (trackedFiles !== null) {
  for (const finding of findings.values()) {
    if (finding.severity === 'BLOCKER' && !trackedFiles.has(finding.path)) {
      finding.severity = 'LOCAL_SECRET';
    }
  }
}

const severityOrder = { BLOCKER: 0, LOCAL_SECRET: 1, REVIEW: 2, INFO: 3 };
const ordered = [...findings.values()].sort(
  (left, right) =>
    severityOrder[left.severity] - severityOrder[right.severity] ||
    left.path.localeCompare(right.path) ||
    left.type.localeCompare(right.type)
);
const counts = { BLOCKER: 0, LOCAL_SECRET: 0, REVIEW: 0, INFO: 0 };
for (const finding of ordered) counts[finding.severity] += 1;

console.log('SERVLY PHASE 2 SECRET PATH/TYPE AUDIT');
console.log(
  `SUMMARY: BLOCKER=${counts.BLOCKER} LOCAL_SECRET=${counts.LOCAL_SECRET} REVIEW=${counts.REVIEW} INFO=${counts.INFO}`
);
for (const finding of ordered) {
  console.log(`${finding.severity}: ${finding.type} — ${finding.path}`);
}
console.log('No credential values or matching source lines were printed.');

if (counts.BLOCKER > 0) process.exitCode = 2;