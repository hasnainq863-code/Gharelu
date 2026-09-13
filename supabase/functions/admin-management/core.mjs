export const ADMIN_ROLES = Object.freeze(['admin', 'superAdmin', 'rootSuperAdmin']);
export const MANAGEMENT_ROLES = Object.freeze(['superAdmin', 'rootSuperAdmin']);
export const TEMPORARY_PASSWORD_LIFETIME_MS = 24 * 60 * 60 * 1000;
export const REAUTH_TICKET_LIFETIME_MS = 5 * 60 * 1000;

export function normalizePakistaniPhone(value) {
  if (typeof value !== 'string' || value.length > 32) return null;
  const compact = value.trim().replace(/[\s().-]/g, '');
  const phone = compact.startsWith('+923') ? compact
    : compact.startsWith('923') ? `+${compact}`
    : compact.startsWith('03') ? `+92${compact.slice(1)}` : '';
  return /^\+923\d{9}$/.test(phone) ? phone : null;
}

export function explicitActiveAdministrator(user) {
  return user?.isAdmin === true && user?.accountStatus === 'active' && ADMIN_ROLES.includes(user?.adminRole);
}

export function requireManager(user) {
  if (!explicitActiveAdministrator(user) || !MANAGEMENT_ROLES.includes(user.adminRole)) {
    throw new AdminManagementError('forbidden', 403);
  }
  return user;
}

export function requireValidRole(role) {
  if (role !== 'admin' && role !== 'superAdmin') throw new AdminManagementError('invalid-role', 400);
  return role;
}

export function protectRoot(target, operation) {
  if (target?.adminRole === 'rootSuperAdmin') {
    throw new AdminManagementError(`root-protected:${operation}`, 403);
  }
}

export function validateTargetForGrant(target) {
  if (!target || typeof target.uid !== 'string') throw new AdminManagementError('target-not-found', 404);
  if (target.accountStatus !== 'active') throw new AdminManagementError('target-not-active', 409);
  protectRoot(target, 'grant');
}

export function temporaryPasswordState(now = Date.now()) {
  return { mustChangePassword: true, temporaryPasswordExpiresAt: new Date(now + TEMPORARY_PASSWORD_LIFETIME_MS) };
}

export function temporaryPasswordIsUsable(user, now = Date.now()) {
  if (user?.mustChangePassword !== true) return false;
  const expiry = Date.parse(user?.temporaryPasswordExpiresAt ?? '');
  return Number.isFinite(expiry) && expiry > now;
}

export class ReauthenticationTickets {
  constructor({ randomId, now = () => Date.now() }) { this.randomId = randomId; this.now = now; this.tickets = new Map(); }
  issue(actorUid, action) {
    if (!actorUid || !action) throw new AdminManagementError('invalid-ticket-request', 400);
    const token = this.randomId();
    this.tickets.set(token, { actorUid, action, expiresAt: this.now() + REAUTH_TICKET_LIFETIME_MS });
    return token;
  }
  consume(token, actorUid, action) {
    const ticket = this.tickets.get(token); this.tickets.delete(token);
    if (!ticket || ticket.actorUid !== actorUid || ticket.action !== action || ticket.expiresAt <= this.now()) {
      throw new AdminManagementError('reauth-required', 401);
    }
  }
}

export async function provisionAdministrator({ phone, password, role, actor, ticket, dependencies, failAt }) {
  requireManager(actor); requireValidRole(role);
  if (!normalizePakistaniPhone(phone)) throw new AdminManagementError('invalid-phone', 400);
  if (typeof password !== 'string' || password.length < 8) throw new AdminManagementError('invalid-password', 400);
  dependencies.tickets.consume(ticket, actor.uid, 'createAdministrator');
  if (await dependencies.auth.findByPhone(normalizePakistaniPhone(phone))) throw new AdminManagementError('account-exists', 409);
  let authUser = null;
  try {
    authUser = await dependencies.auth.create({ phone: normalizePakistaniPhone(phone), password });
    if (failAt === 'after-auth') throw new Error('injected-after-auth');
    const state = temporaryPasswordState(dependencies.now());
    await dependencies.authority.commitProvision({ actor, targetUid: authUser.id, phone: normalizePakistaniPhone(phone), role, ...state });
    if (failAt === 'after-authority') throw new Error('injected-after-authority');
    await dependencies.auth.revoke(authUser.id);
    return { uid: authUser.id, phone: normalizePakistaniPhone(phone), role, mustChangePassword: true };
  } catch (error) {
    if (authUser) {
      await dependencies.authority.removePrivilege(authUser.id).catch(() => {});
      await dependencies.auth.delete(authUser.id).catch(() => dependencies.auth.disable(authUser.id).catch(() => {}));
    }
    throw error;
  }
}

export class AdminManagementError extends Error {
  constructor(code, status) { super(code); this.code = code; this.status = status; }
}
