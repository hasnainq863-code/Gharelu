import assert from 'node:assert/strict';
import { AdminManagementError } from '../supabase/functions/admin-management/core.mjs';
import { createAdminManagementHandler } from '../supabase/functions/admin-management/http_handler.mjs';

const ids = {
  manager: '11111111-1111-4111-8111-111111111111',
  admin: '22222222-2222-4222-8222-222222222222',
  customer: '33333333-3333-4333-8333-333333333333',
  target: '44444444-4444-4444-8444-444444444444',
  root: '55555555-5555-4555-8555-555555555555',
};
const users = new Map([
  [ids.manager, { uid: ids.manager, isAdmin: true, accountStatus: 'active', adminRole: 'superAdmin' }],
  [ids.admin, { uid: ids.admin, isAdmin: true, accountStatus: 'active', adminRole: 'admin' }],
  [ids.customer, { uid: ids.customer, isAdmin: false, accountStatus: 'active' }],
  [ids.target, { uid: ids.target, isAdmin: false, accountStatus: 'active', fullName: 'Target' }],
  [ids.root, { uid: ids.root, isAdmin: true, accountStatus: 'active', adminRole: 'rootSuperAdmin' }],
]);
const tickets = new Map();
const calls = [];
const dependencies = {
  now: () => 0,
  response: (body, status) => new Response(JSON.stringify(body), { status }),
  readBody: (request) => request.json(),
  safeLog: (message) => calls.push(['log', message]),
  authenticate: async (token) => {
    const uid = token.replace(/^x{32}/, '');
    if (!users.has(uid)) throw new AdminManagementError('authentication-required', 401);
    return { uid, phone: '+923001234567' };
  },
  verifyPassword: async (_identity, password) => {
    if (password !== 'correct-password') throw new AdminManagementError('authentication-required', 401);
  },
  issueTicket: async ({ actorUid, action, targetUid }) => {
    const ticket = `ticket-${tickets.size + 1}`.padEnd(64, 'x');
    tickets.set(ticket, { actorUid, action, targetUid });
    return { ticket };
  },
  tickets: {
    consume: async (ticket, actorUid, action, targetUid = null) => {
      const value = tickets.get(ticket); tickets.delete(ticket);
      if (!value || value.actorUid !== actorUid || value.action !== action || value.targetUid !== targetUid) {
        throw new AdminManagementError('reauth-required', 401);
      }
      calls.push(['ticket', action, targetUid]);
    },
  },
  auth: {
    findByPhone: async () => ({ id: ids.target, phone: '+923001234567' }),
    create: async () => ({ id: ids.target }),
    revoke: async (uid) => calls.push(['revoke', uid]),
    updatePassword: async (uid) => calls.push(['password', uid]),
    delete: async (uid) => calls.push(['delete', uid]),
    disable: async (uid) => calls.push(['disable', uid]),
    revokeOthers: async (uid) => calls.push(['others', uid]),
  },
  authority: {
    getUser: async (uid) => users.get(uid) ?? null,
    commitRole: async (value) => calls.push(['role', value]),
    commitProvision: async (value) => calls.push(['provision', value]),
    removePrivilege: async (uid) => calls.push(['removePrivilege', uid]),
    commitPasswordReset: async (value) => calls.push(['reset', value]),
    completeTemporaryPassword: async (uid) => calls.push(['complete', uid]),
  },
};
const handler = createAdminManagementHandler(dependencies);
const invoke = async (uid, body, token = true) => {
  const headers = token ? { Authorization: `Bearer ${'x'.repeat(32)}${uid}`, 'Content-Type': 'application/json' } : { 'Content-Type': 'application/json' };
  const response = await handler(new Request('http://local/admin-management', { method: 'POST', headers, body: JSON.stringify(body) }));
  return { status: response.status, body: await response.json() };
};
const ticketFor = async (uid, action, targetUid = null) => {
  const issued = await invoke(uid, { action: 'issueReauthTicket', intendedAction: action, targetUid, password: 'correct-password' });
  assert.equal(issued.status, 200);
  return issued.body.ticket;
};

assert.equal((await invoke(ids.manager, { action: 'unknown' })).status, 400);
assert.equal((await invoke(ids.manager, { action: 'lookupAccount', phone: '03001234567' }, false)).status, 401);
assert.equal((await invoke(ids.customer, { action: 'lookupAccount', phone: '03001234567' })).status, 403);
assert.equal((await invoke(ids.admin, { action: 'lookupAccount', phone: '03001234567' })).status, 403);
console.log('PASS 1: operation allowlist and caller authorization fail closed');

const lookup = await invoke(ids.manager, { action: 'lookupAccount', phone: '0300 1234567' });
assert.equal(lookup.status, 200); assert.equal(lookup.body.account.uid, ids.target); assert.equal(lookup.body.account.fullName, 'Target');
console.log('PASS 2: manager receives only the safe existing-account projection');

const grantTicket = await ticketFor(ids.manager, 'grantRole', ids.target);
assert.equal((await invoke(ids.manager, { action: 'grantRole', targetUid: ids.target, role: 'admin', ticket: grantTicket })).status, 200);
assert.equal((await invoke(ids.manager, { action: 'grantRole', targetUid: ids.target, role: 'admin', ticket: grantTicket })).status, 401);
console.log('PASS 3: role grant consumes a target-bound ticket once');

users.set(ids.target, { uid: ids.target, isAdmin: true, accountStatus: 'active', adminRole: 'admin' });
const promoteTicket = await ticketFor(ids.manager, 'changeRole', ids.target);
assert.equal((await invoke(ids.manager, { action: 'changeRole', targetUid: ids.target, role: 'superAdmin', ticket: promoteTicket })).status, 200);
users.set(ids.target, { uid: ids.target, isAdmin: true, accountStatus: 'active', adminRole: 'superAdmin' });
const demoteTicket = await ticketFor(ids.manager, 'changeRole', ids.target);
assert.equal((await invoke(ids.manager, { action: 'changeRole', targetUid: ids.target, role: 'admin', ticket: demoteTicket })).status, 200);
console.log('PASS 4: promotion and demotion use the verified mutation service');

for (const action of ['changeRole', 'removeRole', 'resetPassword']) {
  const rootTicket = await ticketFor(ids.manager, action, ids.root);
  const payload = { action, targetUid: ids.root, ticket: rootTicket, role: 'admin', temporaryPassword: 'temporary-pass' };
  assert.equal((await invoke(ids.manager, payload)).status, 403);
}
console.log('PASS 5: Root is protected across every target mutation');

const resetTicket = await ticketFor(ids.manager, 'resetPassword', ids.target);
const reset = await invoke(ids.manager, { action: 'resetPassword', targetUid: ids.target, ticket: resetTicket, temporaryPassword: 'temporary-pass' });
assert.equal(reset.status, 200); assert.equal(reset.body.mustChangePassword, true);
assert.ok(calls.some(([name, uid]) => name === 'revoke' && uid === ids.target));
assert.equal(JSON.stringify(reset).includes('temporary-pass'), false);
console.log('PASS 6: reset sets temporary lifecycle, revokes sessions, and returns no secret');

users.set(ids.admin, { ...users.get(ids.admin), mustChangePassword: true, temporaryPasswordExpiresAt: new Date(86400000).toISOString() });
assert.equal((await invoke(ids.admin, { action: 'issueReauthTicket', intendedAction: 'switchToAdmin', password: 'correct-password' })).status, 403);
const complete = await invoke(ids.admin, { action: 'completeTemporaryPassword', newPassword: 'new-password' });
assert.equal(complete.status, 200); assert.equal(complete.body.mustChangePassword, false);
console.log('PASS 7: temporary Admin is operationally blocked and can only complete their own password');

users.set(ids.admin, { ...users.get(ids.admin), mustChangePassword: false });
const switchTicket = await ticketFor(ids.admin, 'switchToAdmin');
assert.equal((await invoke(ids.admin, { action: 'consumeSwitchToAdmin', ticket: switchTicket })).status, 200);
console.log('PASS 8: normal Admin can reauthenticate for Customer-to-Admin switching');

assert.equal(JSON.stringify(calls).includes('correct-password'), false);
assert.equal(JSON.stringify(calls).includes('temporary-pass'), false);
console.log('ADMIN MANAGEMENT HTTP ADAPTER TEST: PASSED (8 groups)');
