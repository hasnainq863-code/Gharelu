import assert from 'node:assert/strict';
import {
  AdminManagementError, ReauthenticationTickets, explicitActiveAdministrator,
  normalizePakistaniPhone, protectRoot, provisionAdministrator, requireManager,
  temporaryPasswordIsUsable, temporaryPasswordState,
} from '../supabase/functions/admin-management/core.mjs';

const root = { uid: 'root', isAdmin: true, accountStatus: 'active', adminRole: 'rootSuperAdmin' };
const superAdmin = { uid: 'super', isAdmin: true, accountStatus: 'active', adminRole: 'superAdmin' };
const admin = { uid: 'admin', isAdmin: true, accountStatus: 'active', adminRole: 'admin' };
const denied = [null, {}, { uid: 'customer', isAdmin: false, accountStatus: 'active' }, admin, { ...superAdmin, accountStatus: 'suspended' }];
for (const actor of denied) assert.throws(() => requireManager(actor), AdminManagementError);
assert.equal(requireManager(root), root); assert.equal(requireManager(superAdmin), superAdmin);
assert.equal(explicitActiveAdministrator({ ...admin, adminRole: undefined }), false);
assert.throws(() => protectRoot(root, 'remove'), /root-protected/);
assert.equal(normalizePakistaniPhone('0300 1234567'), '+923001234567');

let now = 1_000_000; let sequence = 0;
const tickets = new ReauthenticationTickets({ randomId: () => `ticket-${++sequence}`, now: () => now });
const ticket = tickets.issue(superAdmin.uid, 'createAdministrator');
assert.throws(() => tickets.consume(ticket, superAdmin.uid, 'resetPassword'), /reauth-required/);
const expiring = tickets.issue(superAdmin.uid, 'createAdministrator'); now += 5 * 60 * 1000;
assert.throws(() => tickets.consume(expiring, superAdmin.uid, 'createAdministrator'), /reauth-required/);
const singleUse = tickets.issue(superAdmin.uid, 'createAdministrator'); tickets.consume(singleUse, superAdmin.uid, 'createAdministrator');
assert.throws(() => tickets.consume(singleUse, superAdmin.uid, 'createAdministrator'), /reauth-required/);

const temp = temporaryPasswordState(0);
assert.equal(temporaryPasswordIsUsable({ ...temp, temporaryPasswordExpiresAt: temp.temporaryPasswordExpiresAt.toISOString() }, 1), true);
assert.equal(temporaryPasswordIsUsable({ ...temp, temporaryPasswordExpiresAt: temp.temporaryPasswordExpiresAt.toISOString() }, 24 * 60 * 60 * 1000), false);

const calls = [];
const dependencies = {
  now: () => 0,
  tickets: new ReauthenticationTickets({ randomId: () => 'provision-ticket', now: () => 0 }),
  auth: {
    findByPhone: async () => null,
    create: async () => { calls.push('create'); return { id: 'new-admin' }; },
    revoke: async () => calls.push('revoke'),
    delete: async () => calls.push('delete'),
    disable: async () => calls.push('disable'),
  },
  authority: {
    commitProvision: async () => calls.push('commit'),
    removePrivilege: async () => calls.push('removePrivilege'),
  },
};
const issue = () => dependencies.tickets.issue(superAdmin.uid, 'createAdministrator');
const result = await provisionAdministrator({ phone: '03001234567', password: 'temporary-pass', role: 'admin', actor: superAdmin, ticket: issue(), dependencies });
assert.equal(result.mustChangePassword, true); assert.deepEqual(calls, ['create', 'commit', 'revoke']);
calls.length = 0;
await assert.rejects(() => provisionAdministrator({ phone: '03001234567', password: 'temporary-pass', role: 'admin', actor: superAdmin, ticket: issue(), dependencies, failAt: 'after-auth' }));
assert.deepEqual(calls, ['create', 'removePrivilege', 'delete']);
assert.equal(JSON.stringify(calls).includes('temporary-pass'), false);
console.log('ADMIN MANAGEMENT BACKEND CONTRACT TEST: PASSED');
