import assert from 'node:assert/strict';
import fs from 'node:fs';

const sourceUrl = new URL(
  '../lib/features/worker/presentation/controllers/worker_home_controller.dart',
  import.meta.url,
);

const source = fs
  .readFileSync(sourceUrl, 'utf8')
  .replace(/\r\n/g, '\n');

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  /_presenceRecoveryDelays\s*=\s*<Duration>\[\s*Duration\(seconds:\s*2\),\s*Duration\(seconds:\s*5\),\s*Duration\(seconds:\s*10\),\s*\]/s.test(
    source,
  ),
  'discovery recovery delays are exactly 2s, 5s, and 10s',
);

check(
  source.includes('int _presenceRecoveryAttempt = 0;') &&
    source.includes('int _presenceRecoveryGeneration = 0;'),
  'discovery recovery tracks bounded attempts and lifecycle generation',
);

check(
  /_presencePublisher\.errors\.listen[\s\S]*?!_presencePublisher\.isRunning[\s\S]*?_schedulePresenceRecovery\(\);/.test(
    source,
  ),
  'publisher errors trigger recovery only after discovery has actually stopped',
);

check(
  /void _schedulePresenceRecovery\(\)[\s\S]*?_presenceRecoveryAttempt >= _presenceRecoveryDelays\.length/.test(
    source,
  ),
  'recovery scheduler is bounded by configured attempts',
);

check(
  /_presenceRecoveryTimer != null[\s\S]*?return;/.test(source),
  'only one discovery recovery timer can be pending',
);

check(
  /final delay = _presenceRecoveryDelays\[_presenceRecoveryAttempt\];[\s\S]*?Timer\(delay/.test(
    source,
  ),
  'each discovery retry uses its matching bounded delay',
);

check(
  /Future<void> _attemptPresenceRecovery\(int generation\) async[\s\S]*?_presenceRecoveryAttempt \+= 1;[\s\S]*?_presencePublisher\.start\(workerId: workerId\)/.test(
    source,
  ),
  'actual restart attempt is counted before publisher startup',
);

check(
  /if \(started && _presencePublisher\.isRunning\)[\s\S]*?_cancelPresenceRecovery\(\);[\s\S]*?_errorMessage = null;/.test(
    source,
  ),
  'successful recovery resets retries and clears the transient error',
);

check(
  /_presenceRecoveryAttempt >= _presenceRecoveryDelays\.length[\s\S]*?_finishPresenceRecoveryFailure\(generation\)/.test(
    source,
  ),
  'exhausted recovery enters a finite failure path',
);

check(
  /Future<void> _finishPresenceRecoveryFailure\(int generation\) async[\s\S]*?_isOnline = false;[\s\S]*?await _stopListening\(\);[\s\S]*?_requests\.clear\(\);/.test(
    source,
  ),
  'exhausted discovery recovery safely takes the worker offline',
);

check(
  /if \(!value\) \{[\s\S]*?_cancelPresenceRecovery\(\);/.test(source),
  'manual Offline cancels pending and in-flight discovery recovery',
);

check(
  /if \(booking != null\) \{[\s\S]*?_cancelPresenceRecovery\(\);/.test(
    source,
  ),
  'accepted booking cancels pre-acceptance discovery recovery',
);

check(
  /void dispose\(\)[\s\S]*?_cancelPresenceRecovery\(\);/.test(source),
  'controller disposal cancels discovery recovery',
);

check(
  /_presenceRecoveryGeneration \+= 1;/.test(source),
  'recovery cancellation invalidates stale asynchronous restart results',
);

check(
  !source.includes('while (true)') &&
    !source.includes('for (;;)') &&
    !source.includes('Timer.periodic(const Duration(seconds: 2)'),
  'discovery recovery introduces no infinite retry loop',
);

console.log('');
console.log(
  `PHASE 3B-B2 DISCOVERY RECOVERY CONTRACT: ${passed}/15 PASSED`,
);