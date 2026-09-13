import {
  AdminManagementError,
  explicitActiveAdministrator,
  normalizePakistaniPhone,
  provisionAdministrator,
  requireManager,
} from './core.mjs';
import { AdminMutationService } from './operations.mjs';

const managementActions = new Set([
  'lookupAccount',
  'listAdministrators',
  'createAdministrator',
  'grantRole',
  'changeRole',
  'removeRole',
  'resetPassword',
]);
const ticketActions = new Set([
  'createAdministrator',
  'grantRole',
  'changeRole',
  'removeRole',
  'resetPassword',
  'switchToAdmin',
]);
const supportedActions = new Set([
  ...managementActions,
  'issueReauthTicket',
  'completeTemporaryPassword',
  'consumeSwitchToAdmin',
]);

export function createAdminManagementHandler(dependencies) {
  const mutations = new AdminMutationService(dependencies);
  return async function handle(request) {
    if (request.method === 'OPTIONS') return dependencies.response({ ok: true }, 200);
    if (request.method !== 'POST') return dependencies.response({ error: 'Method not allowed.' }, 405);
    try {
      const token = bearerToken(request.headers.get('Authorization'));
      const body = await dependencies.readBody(request);
      const action = body.action;
      if (!supportedActions.has(action)) throw new AdminManagementError('unsupported-operation', 400);
      const identity = await dependencies.authenticate(token);
      const actor = await dependencies.authority.getUser(identity.uid);
      if (!explicitActiveAdministrator(actor)) throw new AdminManagementError('forbidden', 403);
      if (action !== 'completeTemporaryPassword' && actor.mustChangePassword === true) {
        throw new AdminManagementError('temporary-password-change-required', 403);
      }
      if (managementActions.has(action)) requireManager(actor);

      if (action === 'lookupAccount') return dependencies.response(await lookup(body, dependencies), 200);
      if (action === 'listAdministrators') return dependencies.response({ administrators: await dependencies.listAdministrators() }, 200);
      if (action === 'issueReauthTicket') {
        if (!ticketActions.has(body.intendedAction)) throw new AdminManagementError('invalid-reauth-action', 400);
        if (body.intendedAction !== 'switchToAdmin') requireManager(actor);
        await dependencies.verifyPassword(identity, body.password);
        const issued = await dependencies.issueTicket({
          actorUid: actor.uid,
          action: body.intendedAction,
          targetUid: optionalUid(body.targetUid),
        });
        return dependencies.response({ ticket: issued.ticket, expiresInSeconds: 300 }, 200);
      }
      if (action === 'createAdministrator') {
        const result = await provisionAdministrator({
          phone: body.phone,
          password: body.temporaryPassword,
          role: body.role,
          actor,
          ticket: body.ticket,
          dependencies,
        });
        return dependencies.response(result, 201);
      }
      if (action === 'grantRole') return dependencies.response(await mutations.grantRole({ actor, targetUid: requiredUid(body.targetUid), role: body.role, ticket: body.ticket }), 200);
      if (action === 'changeRole') return dependencies.response(await mutations.changeRole({ actor, targetUid: requiredUid(body.targetUid), role: body.role, ticket: body.ticket }), 200);
      if (action === 'removeRole') return dependencies.response(await mutations.removeRole({ actor, targetUid: requiredUid(body.targetUid), ticket: body.ticket }), 200);
      if (action === 'resetPassword') return dependencies.response(await mutations.resetPassword({ actor, targetUid: requiredUid(body.targetUid), password: body.temporaryPassword, ticket: body.ticket }), 200);
      if (action === 'completeTemporaryPassword') return dependencies.response(await mutations.completeTemporaryPassword({ actor, password: body.newPassword }), 200);
      await dependencies.tickets.consume(body.ticket, actor.uid, 'switchToAdmin', null);
      return dependencies.response({ uid: actor.uid, adminRole: actor.adminRole, authorized: true }, 200);
    } catch (error) {
      const status = error instanceof AdminManagementError ? error.status : 500;
      if (status === 500) dependencies.safeLog('admin-management request failed');
      return dependencies.response({ error: status === 500 ? 'Admin management is unavailable.' : safeMessage(error.code) }, status);
    }
  };
}

async function lookup(body, dependencies) {
  const phone = normalizePakistaniPhone(body.phone);
  if (!phone) throw new AdminManagementError('invalid-phone', 400);
  const authUser = await dependencies.auth.findByPhone(phone);
  if (!authUser) return { exists: false, phone };
  const profile = await dependencies.authority.getUser(authUser.id);
  return {
    exists: true,
    account: {
      uid: authUser.id,
      fullName: profile?.fullName ?? null,
      phone,
      accountStatus: profile?.accountStatus ?? null,
      isAdmin: profile?.isAdmin === true,
      adminRole: profile?.adminRole ?? null,
    },
  };
}

function bearerToken(value) {
  if (typeof value !== 'string' || !value.startsWith('Bearer ')) throw new AdminManagementError('authentication-required', 401);
  const token = value.slice(7);
  if (token.length < 32 || token.length > 8192 || /\s/.test(token)) throw new AdminManagementError('authentication-required', 401);
  return token;
}
function requiredUid(value) {
  if (typeof value !== 'string' || !/^[0-9a-f-]{36}$/i.test(value)) throw new AdminManagementError('invalid-target', 400);
  return value;
}
function optionalUid(value) { return value == null ? null : requiredUid(value); }
function safeMessage(code) {
  const messages = {
    'authentication-required': 'Authentication required.',
    forbidden: 'Administrative access denied.',
    'reauth-required': 'Password verification has expired. Please verify again.',
    'root-protected:grant': 'Root Super Admin is permanently protected.',
    'root-protected:change-role': 'Root Super Admin is permanently protected.',
    'root-protected:remove': 'Root Super Admin is permanently protected.',
    'root-protected:reset-password': 'Root password recovery uses the trusted operator process.',
    'temporary-password-expired': 'The temporary password has expired. Ask a Super Admin to reset it.',
    'account-exists': 'An account already exists for this phone number.',
    'role-already-assigned': 'This administrator already has that role.',
    'target-not-active': 'The target account must be active.',
    'target-not-active-admin': 'The target administrator must be active.',
    'stale-role': 'Administrator authority changed. Refresh and try again.',
  };
  return messages[code] ?? 'The requested administrative action could not be completed.';
}
