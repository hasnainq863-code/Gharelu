import assert from 'node:assert/strict';
import fs from 'node:fs';

const functionPath = new URL(
  '../supabase/functions/dispatch-notifications/index.ts',
  import.meta.url,
);
const source = fs.readFileSync(functionPath, 'utf8');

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

assert.match(source, /request\.method !== 'POST'/, 'only POST is accepted');
assert.match(source, /verifyCronRequest\(request\)/, 'cron authentication is mandatory');
assert.match(source, /const eventBatchLimit = 25;/, 'event recovery is bounded');
assert.match(source, /const notificationBatchLimit = 25;/, 'delivery work is bounded');
assert.match(source, /const deviceBatchLimit = 20;/, 'recipient devices are bounded');
assert.match(
  source,
  /const fcmRequestTimeoutMilliseconds = 10_000;/,
  'FCM requests have a fixed timeout',
);
assert.match(
  source,
  /NOTIFICATION_PROCESSING_LEASE_MINUTES'[\s\S]*10,[\s\S]*5,[\s\S]*60/,
  'claim lease has trusted bounds',
);
assert.ok(
  source.indexOf('await recoverStaleClaims') < source.indexOf('await expandNewBookingEvents'),
  'stale claims are recovered before new work is claimed',
);
assert.match(
  source,
  /processingDocuments\([\s\S]*'notification_events',[\s\S]*eventBatchLimit/,
  'processing event claims are queried with the event limit',
);
assert.match(
  source,
  /processingDocuments\([\s\S]*'notifications',[\s\S]*notificationBatchLimit/,
  'processing delivery claims are queried with the delivery limit',
);
assert.match(
  source,
  /\['newBooking', 'offerReceived'\]\.includes\(String\(event\.type\)\) \? 'pending' : 'failed'/,
  'only deterministic booking events are retryable',
);
assert.match(
  source,
  /notification_events\/\$\{eventId\}[\s\S]*updateTime: eventDocument\.updateTime/,
  'event recovery uses compare-and-swap',
);
assert.match(
  source,
  /notifications\/\$\{notificationId\}[\s\S]*status: 'failed'[\s\S]*updateTime: notificationDocument\.updateTime/,
  'unknown external delivery outcomes fail closed with compare-and-swap',
);
assert.doesNotMatch(
  functionBody('recoverStaleClaims').slice(
    functionBody('recoverStaleClaims').indexOf('for (const notificationDocument'),
  ),
  /status: 'pending'/,
  'stale push deliveries are never replayed',
);
assert.match(
  functionBody('updateDelivery'),
  /processingAt: null/,
  'terminal delivery clears its lease',
);
assert.match(
  functionBody('updateEvent'),
  /processingAt: null/,
  'terminal event processing clears its lease',
);

const text = (value) => typeof value === 'string' && value.trim() ? value.trim() : null;
const leaseExpired = new Function(
  'text',
  'value',
  'cutoff',
  functionBody('leaseExpired'),
).bind(null, text);
const cutoff = new Date('2026-08-13T12:00:00.000Z');
assert.equal(leaseExpired('2026-08-13T11:59:59.000Z', cutoff), true, 'old lease expires');
assert.equal(leaseExpired('2026-08-13T12:00:00.000Z', cutoff), true, 'boundary expires');
assert.equal(leaseExpired('2026-08-13T12:00:01.000Z', cutoff), false, 'fresh lease survives');
assert.equal(leaseExpired('not-a-date', cutoff), true, 'invalid lease fails closed');
assert.equal(leaseExpired(null, cutoff), true, 'missing lease fails closed');

const boundedInteger = new Function(
  'raw',
  'fallback',
  'min',
  'max',
  functionBody('boundedInteger'),
);
assert.equal(boundedInteger(undefined, 10, 5, 60), 10, 'missing lease uses default');
assert.equal(boundedInteger('1', 10, 5, 60), 5, 'lease minimum is enforced');
assert.equal(boundedInteger('999', 10, 5, 60), 60, 'lease maximum is enforced');

assert.match(
  source,
  /jsonResponse\(\{ error: 'Notification delivery processing failed\.' \}, 500\)/,
  'internal failures return a generic response',
);

assert.match(
  source,
  /listDocuments\([\s\S]*`users\/\$\{recipientId\}\/devices`[\s\S]*deviceBatchLimit/,
  'device reads apply the device limit',
);
assert.match(
  source,
  /\.slice\(\s*0,\s*deviceBatchLimit\s*,?\s*\)/,
  'unique tokens are capped independently of list behavior',
);
assert.match(
  functionBody('sendMessage'),
  /signal: AbortSignal\.timeout\(fcmRequestTimeoutMilliseconds\)/,
  'each FCM request is time-bounded',
);
assert.match(
  functionBody('sendMessage'),
  /catch \(_\)[\s\S]*outcome: 'unknownFailure'/,
  'network exceptions remain unknown and are not treated as invalid tokens',
);

const textValue = (value) => typeof value === 'string' && value.trim() ? value.trim() : null;
const pushToken = new Function(
  'text',
  'value',
  functionBody('pushToken'),
).bind(null, textValue);
assert.equal(pushToken('x'.repeat(31)), null, 'short tokens are rejected');
assert.equal(pushToken('x'.repeat(32)), 'x'.repeat(32), 'minimum token is accepted');
assert.equal(pushToken('x'.repeat(4096)), 'x'.repeat(4096), 'maximum token is accepted');
assert.equal(pushToken('x'.repeat(4097)), null, 'oversized tokens are rejected');

console.log('Dispatch notification security: 34 checks passed.');

// Exercise the trusted event expansion with an in-memory Firestore boundary.
const { stripTypeScriptTypes } = await import('node:module');
const executable = stripTypeScriptTypes(source.replace(/import\s*\{[\s\S]*?\}\s*from\s*'[^']+';/g, ''));
const api = new Function('Deno', 'decodeDocument', 'documentId',
  executable + '\nreturn { expandOfferReceivedEvents, expandNewBookingEvents, newBookingNotificationDeliverable };')(
    { serve() {} }, (document) => document.data, (document) => document.id);
const documents = new Map([
  ['notification_events/b_w_offerReceived', { type: 'offerReceived', bookingId: 'b', workerId: 'w', status: 'pending' }],
  ['bookings/b', { customerId: 'c', status: 'searching' }],
  ['offers/b_w', { bookingId: 'b', workerId: 'w', status: 'pending' }],
]);
const wrap = (path, data) => ({ id: path.split('/').at(-1), data, updateTime: 'v1' });
const store = {
  async runQuery() { return [...documents].filter(([path, data]) => path.startsWith('notification_events/') && data.status === 'pending').map(([path, data]) => wrap(path, data)); },
  async getDocument(path) { return documents.has(path) ? wrap(path, documents.get(path)) : null; },
  updateWrite(path, values, options) { return { path, values, options }; },
  async commit(writes) { for (const write of writes) documents.set(write.path, { ...documents.get(write.path), ...write.values }); },
};
await api.expandOfferReceivedEvents(store);
const received = documents.get('notifications/b_w_offerReceived_c');
assert.equal(received?.recipientId, 'c');
assert.equal(received?.senderId, 'w');
assert.deepEqual(received?.data, { type: 'offerReceived', bookingId: 'b' });
assert.equal(received?.body, 'A worker sent an offer for your booking.');
assert.equal(documents.get('notification_events/b_w_offerReceived').status, 'completed');
received.status = 'sent';
documents.get('notification_events/b_w_offerReceived').status = 'pending';
await api.expandOfferReceivedEvents(store);
assert.equal(documents.get('notifications/b_w_offerReceived_c').status, 'sent', 'retry cannot reset delivered notification');
documents.set('notification_events/b_intruder_offerReceived', { type: 'offerReceived', bookingId: 'b', workerId: 'intruder', recipientId: 'arbitrary', status: 'pending' });
await api.expandOfferReceivedEvents(store);
assert.equal([...documents.keys()].filter((path) => path.startsWith('notifications/')).length, 1);
console.log('Trusted offer notification expansion: recipient, safe metadata, retry and forged worker checks passed.');
documents.set('bookings/b', { customerId: 'c', serviceId: 'plumber', bookingType: 'instant', status: 'searching', searchingAt: new Date(), selectedWorkerId: null, acceptedOfferId: null });
documents.set('job_requests/b', { bookingId: 'b', serviceId: 'plumber', bookingType: 'instant', status: 'searching' });
const push = { bookingId: 'b', recipientId: 'w', senderId: 'c' };
const worker = { role: 'worker', accountStatus: 'active', verificationStatus: 'approved', workerProfileComplete: true, servicesProvided: ['plumber'] };
assert.equal(await api.newBookingNotificationDeliverable(store, push, worker), false, 'unmatched Instant worker must not get a push');
documents.set('instant_worker_matches/b_w', { bookingId: 'b', workerId: 'w', bookingType: 'instant', status: 'searching', matchedAt: new Date(), validUntil: new Date(Date.now() + 70000) });
assert.equal(await api.newBookingNotificationDeliverable(store, push, worker), true);
documents.get('instant_worker_matches/b_w').validUntil = new Date(Date.now() - 1);
assert.equal(await api.newBookingNotificationDeliverable(store, push, worker), false);
documents.get('instant_worker_matches/b_w').validUntil = new Date(Date.now() + 70000);
documents.get('bookings/b').targetWorkerId = 'other';
assert.equal(await api.newBookingNotificationDeliverable(store, push, worker), false);
console.log('Instant push matching: absent, valid, expired and targeted match checks passed.');const { newInstantMatchNotification } = await import('../supabase/functions/_shared/instant_match_notification.ts');
const matchNotification = await newInstantMatchNotification(store, 'late', 'w', 'c', 'Plumber');
assert.equal(matchNotification.values.recipientId, 'w');
assert.deepEqual(matchNotification.currentDocument, { exists: false });
assert.deepEqual(matchNotification.values.data, { type: 'newBooking', bookingId: 'late' });
await store.commit([matchNotification]);
assert.equal(await newInstantMatchNotification(store, 'late', 'w', 'c', 'Plumber'), null);
console.log('Maintenance notification: deterministic creation and duplicate suppression passed.');
store.runQuery = async (q) => [...documents].filter(([path,data])=>path.startsWith(q.from[0].collectionId+'/') && (q.from[0].collectionId==='users' || (data.status==='pending' && data.type==='newBooking'))).map(([path,data])=>wrap(path,data));
for (const [city,target,want] of [['islamabad',null,['isb','capital','territory']],['rawalpindi',null,['rwp']],['islamabad','rwp',[]],[undefined,null,[]],['lahore',null,[]]]) {
 documents.clear();
 documents.set('bookings/b',{customerId:'c',serviceId:'plumber',serviceName:'Plumber',bookingType:'scheduled',status:'searching',searchingAt:new Date(),targetWorkerId:target});
 documents.set('job_requests/b',{bookingId:'b',serviceId:'plumber',serviceName:'Plumber',bookingType:'scheduled',status:'searching',serviceCity:city});
 documents.set('notification_events/b_newBooking',{type:'newBooking',bookingId:'b',customerId:'c',serviceName:'Plumber',status:'pending'});
 for(const [id,workerCity] of Object.entries({isb:'Islamabad',capital:'Islamabad Capital',territory:'Islamabad Capital Territory',rwp:'Rawalpindi',missing:undefined,unsupported:'Lahore'})) documents.set('users/'+id,{...worker,city:workerCity});
 await api.expandNewBookingEvents(store);
 const recipients=[...documents].filter(([p])=>p.startsWith('notifications/')).map(([,d])=>d.recipientId).sort();
 assert.deepEqual(recipients,[...want].sort(),'Scheduled fanout '+city+' target '+target);
 if(city==='islamabad' && !target){
  const notification=documents.get('notifications/b_newBooking_isb');
  assert.equal(await api.newBookingNotificationDeliverable(store,notification,documents.get('users/isb')),true);
  documents.get('users/isb').city='Rawalpindi';
  assert.equal(await api.newBookingNotificationDeliverable(store,notification,documents.get('users/isb')),false,'city changed before delivery');
 }
}
console.log('Scheduled dispatcher: both cities, aliases, wrong-city target, missing/invalid city, and stale-city delivery passed.');
