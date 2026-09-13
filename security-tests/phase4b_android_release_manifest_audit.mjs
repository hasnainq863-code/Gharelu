import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const buildRoot = path.join(root, 'build', 'app', 'intermediates');

function walk(dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  const stack = [dir];
  while (stack.length) {
    const current = stack.pop();
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) stack.push(full);
      else out.push(full);
    }
  }
  return out;
}

function read(file) {
  return fs.readFileSync(file, 'utf8');
}

const allFiles = walk(buildRoot);

const manifestCandidates = allFiles
  .filter((p) => path.basename(p) === 'AndroidManifest.xml')
  .filter((p) => /release/i.test(p))
  .map((p) => {
    let text = '';
    try { text = read(p); } catch {}
    const score =
      (/com\.systems\.servly/.test(text) ? 100 : 0) +
      (/uses-permission/.test(text) ? 20 : 0) +
      (/merged_manifest|merged_manifests|packaged_manifests/i.test(p) ? 10 : 0);
    const mtime = fs.statSync(p).mtimeMs;
    return { p, text, score, mtime };
  })
  .sort((a, b) => b.score - a.score || b.mtime - a.mtime);

if (!manifestCandidates.length) {
  console.error('FAIL: No release AndroidManifest.xml was found under build/app/intermediates.');
  console.error('Run: flutter build apk --release');
  process.exit(2);
}

const chosen = manifestCandidates[0];
const manifest = chosen.text;

const blameCandidates = allFiles
  .filter((p) => /manifest.*blame.*report.*\.txt$/i.test(path.basename(p)) || /manifest-merger.*blame.*\.txt$/i.test(path.basename(p)))
  .filter((p) => /release/i.test(p))
  .sort((a,b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);

const blamePath = blameCandidates[0] ?? null;
const blame = blamePath ? read(blamePath) : '';

const permissions = [...manifest.matchAll(/<uses-permission[^>]+android:name="([^"]+)"/g)]
  .map((m) => m[1]);
const uniquePermissions = [...new Set(permissions)].sort();

const findings = [];
const pass = (id, msg, evidence=null) => findings.push({level:'PASS',id,msg,evidence});
const fail = (id, msg, evidence=null) => findings.push({level:'FAIL',id,msg,evidence});
const warn = (id, msg, evidence=null) => findings.push({level:'WARN',id,msg,evidence});
const info = (id, msg, evidence=null) => findings.push({level:'INFO',id,msg,evidence});

info('MERGED_RELEASE_MANIFEST', 'Merged/packaged release manifest selected for audit.', path.relative(root, chosen.p));
info('MERGED_RELEASE_PERMISSIONS', 'Final release permissions after manifest merging.', uniquePermissions);

if (/android\.permission\.POST_NOTIFICATIONS/.test(manifest)) {
  pass('POST_NOTIFICATIONS_PRESENT', 'POST_NOTIFICATIONS is present in the merged release manifest.');
} else {
  fail('POST_NOTIFICATIONS_MISSING', 'POST_NOTIFICATIONS is absent from the merged release manifest even though Servly requests notification permission at runtime.');
}

if (/android\.permission\.ACCESS_FINE_LOCATION/.test(manifest) &&
    /android\.permission\.ACCESS_COARSE_LOCATION/.test(manifest)) {
  pass('FOREGROUND_LOCATION_PRESENT', 'Fine and coarse foreground location permissions are present in the merged release manifest.');
} else {
  fail('FOREGROUND_LOCATION_INCOMPLETE', 'Fine/coarse foreground location permissions are incomplete in the merged release manifest.');
}

if (/android\.permission\.ACCESS_BACKGROUND_LOCATION/.test(manifest)) {
  pass('BACKGROUND_LOCATION_PRESENT', 'Background location is present for accepted worker journeys.');
} else {
  fail('BACKGROUND_LOCATION_MISSING', 'Accepted worker journeys require ACCESS_BACKGROUND_LOCATION in the merged release manifest.');
}

if (
  /android\.permission\.FOREGROUND_SERVICE/.test(manifest) &&
  /android\.permission\.FOREGROUND_SERVICE_LOCATION/.test(manifest)
) {
  pass('LOCATION_FOREGROUND_SERVICE_PRESENT', 'Location foreground-service permissions are present for journey continuity.');
} else {
  fail('LOCATION_FOREGROUND_SERVICE_INCOMPLETE', 'Journey continuity requires both foreground-service permissions.');
}

const legacyStorage = uniquePermissions.filter((p) =>
  p === 'android.permission.READ_EXTERNAL_STORAGE' ||
  p === 'android.permission.WRITE_EXTERNAL_STORAGE'
);
if (legacyStorage.length) {
  warn('LEGACY_STORAGE_PRESENT', 'Legacy external-storage permissions appear in the merged release manifest and need necessity review.', legacyStorage);
} else {
  pass('LEGACY_STORAGE_ABSENT', 'No legacy READ/WRITE_EXTERNAL_STORAGE permission is present.');
}

const mediaPerms = uniquePermissions.filter((p) =>
  p.startsWith('android.permission.READ_MEDIA_')
);
if (mediaPerms.length) {
  warn('ANDROID_MEDIA_PERMISSION_PRESENT', 'Android 13+ media-read permissions appear in the merged release manifest; verify they are required instead of system picker behavior.', mediaPerms);
} else {
  pass('ANDROID_MEDIA_PERMISSION_ABSENT', 'No READ_MEDIA_* permission is present in the merged release manifest.');
}

if (/android\.permission\.CAMERA/.test(manifest)) {
  warn('ANDROID_CAMERA_PERMISSION_PRESENT', 'CAMERA is present in the merged release manifest. Verify whether the chosen image-picker flow needs direct camera permission on the final Android target.');
} else {
  info('ANDROID_CAMERA_PERMISSION_ABSENT', 'CAMERA is not in the merged release manifest. This can be valid for intent/system-picker based capture; physical camera flow still needs testing.');
}

if (/android\.permission\.INTERNET/.test(manifest)) {
  pass('INTERNET_PRESENT', 'INTERNET permission is present.');
} else {
  fail('INTERNET_MISSING', 'INTERNET permission is absent.');
}

const targetMatch = manifest.match(/android:targetSdkVersion="([^"]+)"/);
if (targetMatch) {
  const target = Number(targetMatch[1]);
  info('TARGET_SDK', `Merged manifest targetSdkVersion=${target}.`);
  if (target >= 33) {
    pass('TARGET_SDK_NOTIFICATION_MODEL', 'Target SDK is Android 13+ so runtime POST_NOTIFICATIONS handling is applicable.');
  } else {
    warn('TARGET_SDK_BELOW_33', `targetSdkVersion=${target}; notification permission timing differs from current Android 13+ target behavior.`);
  }
} else {
  warn('TARGET_SDK_NOT_VISIBLE', 'targetSdkVersion was not visible in the selected merged manifest. Confirm it from Gradle/build metadata.');
}

if (blamePath) {
  info('MANIFEST_MERGER_BLAME_REPORT', 'Manifest merger blame/provenance report found.', path.relative(root, blamePath));
  if (/POST_NOTIFICATIONS/.test(blame)) {
    const lines = blame.split(/\r?\n/);
    const hits = [];
    for (let i=0;i<lines.length;i++) {
      if (/POST_NOTIFICATIONS/.test(lines[i])) {
        hits.push(lines.slice(Math.max(0,i-2), Math.min(lines.length,i+4)).join('\n'));
      }
    }
    info('POST_NOTIFICATIONS_PROVENANCE', 'Manifest merger report contains POST_NOTIFICATIONS provenance.', hits.slice(0,3));
  }
} else {
  warn('MANIFEST_BLAME_REPORT_NOT_FOUND', 'No release manifest-merger blame report was found; final permission list is still audited, but plugin provenance is unavailable.');
}

const fails = findings.filter(f=>f.level==='FAIL');
const warns = findings.filter(f=>f.level==='WARN');
const status = fails.length ? 'BLOCKED' : warns.length ? 'REVIEW_REQUIRED' : 'ANDROID_RELEASE_STATIC_CLEAN';

const outDir = path.join(root,'docs','legal','store_submission');
fs.mkdirSync(outDir,{recursive:true});
const report = {
  phase:'4B-B9-C',
  title:'Android Release Manifest & Notification Audit',
  status,
  auditedAt:new Date().toISOString(),
  selectedManifest:path.relative(root, chosen.p),
  blameReport:blamePath ? path.relative(root,blamePath) : null,
  permissions:uniquePermissions,
  findings,
  claims:{
    releaseApkBuilt:true,
    mergedReleaseManifestChecked:true,
    physicalAndroidNotificationPermissionFlowChecked:false,
    physicalPushDeliveryChecked:false,
    playConsoleUpdated:false
  }
};
fs.writeFileSync(path.join(outDir,'phase4b_b9_android_release_manifest_audit.json'),JSON.stringify(report,null,2),'utf8');
const md = [
  '# Servly Phase 4B-B9-C - Android Release Manifest & Notification Audit',
  '',
  `Status: **${status}**`,
  `Generated: ${report.auditedAt}`,
  '',
  `Selected manifest: \`${report.selectedManifest}\``,
  '',
  '## Final merged permissions',
  '',
  ...uniquePermissions.map(p=>`- ${p}`),
  '',
  '## Findings',
  '',
  ...findings.flatMap(f=>[
    `### ${f.level} - ${f.id}`,
    '',
    f.msg,
    ...(f.evidence!==null ? ['', '```json', JSON.stringify(f.evidence,null,2), '```'] : []),
    ''
  ]),
  '## Deliberately not claimed',
  '',
  '- Physical Android notification-permission prompt tested: NO',
  '- Real FCM push delivery tested on release build: NO',
  '- Google Play Console updated: NO',
  ''
].join('\n');
fs.writeFileSync(path.join(outDir,'phase4b_b9_android_release_manifest_audit.md'),md,'utf8');

console.log('');
console.log('SERVLY PHASE 4B-B9-C ANDROID RELEASE MANIFEST AUDIT');
console.log(`STATUS: ${status}`);
console.log('');
for (const f of findings) {
  console.log(`${f.level}: ${f.id}`);
  console.log(`  ${f.msg}`);
  if (Array.isArray(f.evidence)) for (const x of f.evidence) console.log(`    - ${x}`);
  else if (typeof f.evidence === 'string' && f.evidence) console.log(`    ${f.evidence}`);
}
console.log('');
console.log(`SUMMARY: FAIL=${fails.length} WARN=${warns.length} PASS=${findings.filter(f=>f.level==='PASS').length} INFO=${findings.filter(f=>f.level==='INFO').length}`);
console.log('');
console.log('Report: docs\\legal\\store_submission\\phase4b_b9_android_release_manifest_audit.md');
console.log('NO app/runtime source was changed by this audit.');
console.log('NO store submission or production write occurred.');
