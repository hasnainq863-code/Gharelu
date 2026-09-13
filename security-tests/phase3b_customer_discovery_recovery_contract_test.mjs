import assert from 'node:assert/strict';
import fs from 'node:fs';

const sourceUrl = new URL(
  '../lib/features/booking/presentation/controllers/worker_discovery_controller.dart',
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
  'customer discovery recovery delays are exactly 2s, 5s, and 10s',
);

check(
  source.includes('int _presenceRecoveryAttempt = 0;') &&
    source.includes('int _lifecycleVersion = 0;'),
  'customer discovery recovery tracks attempts and lifecycle generation',
);

check(
  /onError:\s*\(Object _\)[\s\S]*?_handlePresenceStreamFailure\(lifecycleVersion\)/.test(
    source,
  ),
  'Realtime stream errors enter discovery recovery',
);

check(
  /onDone:\s*\(\)[\s\S]*?_handlePresenceStreamFailure\(lifecycleVersion\)/.test(
    source,
  ),
  'Realtime stream completion enters discovery recovery',
);

check(
  /Future<void> _handlePresenceStreamFailure\(int lifecycleVersion\) async[\s\S]*?_presenceSubscription = null;[\s\S]*?await subscription\.cancel\(\);/.test(
    source,
  ),
  'dead discovery subscription is detached before recovery',
);

check(
  /void _schedulePresenceRecovery\(int lifecycleVersion\)[\s\S]*?_presenceRecoveryAttempt >= _presenceRecoveryDelays\.length[\s\S]*?_finishPresenceRecoveryFailure/.test(
    source,
  ),
  'customer discovery recovery has a finite exhaustion path',
);

check(
  /_presenceRecoveryTimer != null[\s\S]*?return;/.test(source),
  'only one customer discovery retry timer can be pending',
);

check(
  /final delay = _presenceRecoveryDelays\[_presenceRecoveryAttempt\];[\s\S]*?Timer\(delay/.test(
    source,
  ),
  'each customer discovery retry uses its bounded delay',
);

check(
  /void _attemptPresenceRecovery\(int lifecycleVersion\)[\s\S]*?_presenceRecoveryAttempt \+= 1;[\s\S]*?_attachPresenceStream\(lifecycleVersion\)/.test(
    source,
  ),
  'actual Realtime reconnection attempts are counted',
);

check(
  /_allPresence[\s\S]*?_presenceRecoveryAttempt = 0;[\s\S]*?_errorMessage = null;/.test(
    source,
  ),
  'a healthy Realtime event resets recovery and clears the error',
);

check(
  /void _finishPresenceRecoveryFailure\(int lifecycleVersion\)[\s\S]*?_allPresence\.clear\(\);[\s\S]*?_isListening = false;/.test(
    source,
  ),
  'exhausted recovery clears stale map presence and marks listener stopped',
);

check(
  /Future<void> stop\(\) async[\s\S]*?_lifecycleVersion \+= 1;[\s\S]*?_presenceRecoveryTimer\?\.cancel\(\);/.test(
    source,
  ),
  'explicit stop invalidates pending customer discovery recovery',
);

check(
  /void dispose\(\)[\s\S]*?_lifecycleVersion \+= 1;[\s\S]*?_presenceRecoveryTimer\?\.cancel\(\);/.test(
    source,
  ),
  'dispose invalidates pending customer discovery recovery',
);

check(
  source.includes(
    "'Live nearby-worker map is temporarily unavailable. Worker offers will keep working.'",
  ),
  'existing worker-offer fallback message remains unchanged',
);

check(
  !source.includes('while (true)') &&
    !source.includes('for (;;)') &&
    !source.includes('Timer.periodic(const Duration(seconds: 2)'),
  'customer discovery recovery introduces no infinite retry loop',
);

console.log('');
console.log(
  `PHASE 3B-B3 CUSTOMER DISCOVERY RECOVERY CONTRACT: ${passed}/15 PASSED`,
);