import { AdminManagementError, protectRoot, requireManager, requireValidRole, temporaryPasswordIsUsable, temporaryPasswordState } from './core.mjs';

export class AdminMutationService {
  constructor(dependencies) { this.d = dependencies; }

  async grantRole({ actor, targetUid, role, ticket }) {
    requireManager(actor); requireValidRole(role);
    const target = await this.d.authority.getUser(targetUid);
    if (!target) throw new AdminManagementError('target-not-found', 404);
    protectRoot(target, 'grant');
    if (target.accountStatus !== 'active') throw new AdminManagementError('target-not-active', 409);
    if (target.isAdmin === true && target.adminRole === role) throw new AdminManagementError('role-already-assigned', 409);
    await this.d.tickets.consume(ticket, actor.uid, 'grantRole', targetUid);
    const action = role === 'superAdmin' ? (target.adminRole === 'admin' ? 'adminPromoted' : 'superAdminAdded') : 'adminAdded';
    await this.d.authority.commitRole({ actor, targetUid, expectedRole: target.adminRole ?? null, isAdmin: true, role, action });
    await this.d.auth.revoke(targetUid);
    return { uid: targetUid, role };
  }

  async changeRole({ actor, targetUid, role, ticket }) {
    requireManager(actor); requireValidRole(role);
    const target = await this.d.authority.getUser(targetUid); protectRoot(target, 'change-role');
    if (!target?.isAdmin || target.accountStatus !== 'active') throw new AdminManagementError('target-not-active-admin', 409);
    const valid = (target.adminRole === 'admin' && role === 'superAdmin') || (target.adminRole === 'superAdmin' && role === 'admin');
    if (!valid) throw new AdminManagementError('invalid-role-transition', 409);
    await this.d.tickets.consume(ticket, actor.uid, 'changeRole', targetUid);
    await this.d.authority.commitRole({ actor, targetUid, expectedRole: target.adminRole, isAdmin: true, role,
      action: role === 'superAdmin' ? 'adminPromoted' : 'superAdminDemoted' });
    await this.d.auth.revoke(targetUid);
    return { uid: targetUid, role };
  }

  async removeRole({ actor, targetUid, ticket }) {
    requireManager(actor);
    const target = await this.d.authority.getUser(targetUid); protectRoot(target, 'remove');
    if (!target?.isAdmin) throw new AdminManagementError('target-not-admin', 409);
    await this.d.tickets.consume(ticket, actor.uid, 'removeRole', targetUid);
    await this.d.authority.commitRole({ actor, targetUid, expectedRole: target.adminRole, isAdmin: false, role: null,
      clearTemporaryPassword: true, action: target.adminRole === 'superAdmin' ? 'superAdminRemoved' : 'adminRemoved' });
    await this.d.auth.revoke(targetUid);
    return { uid: targetUid, isAdmin: false };
  }

  async resetPassword({ actor, targetUid, password, ticket }) {
    requireManager(actor);
    if (typeof password !== 'string' || password.length < 8) throw new AdminManagementError('invalid-password', 400);
    const target = await this.d.authority.getUser(targetUid); protectRoot(target, 'reset-password');
    if (!target?.isAdmin || target.accountStatus !== 'active') throw new AdminManagementError('target-not-active-admin', 409);
    await this.d.tickets.consume(ticket, actor.uid, 'resetPassword', targetUid);
    await this.d.auth.updatePassword(targetUid, password);
    const state = temporaryPasswordState(this.d.now());
    try { await this.d.authority.commitPasswordReset({ actor, targetUid, ...state, action: 'adminPasswordReset' }); }
    catch (error) { await this.d.auth.disable(targetUid).catch(() => {}); throw error; }
    await this.d.auth.revoke(targetUid);
    return { uid: targetUid, mustChangePassword: true };
  }

  async completeTemporaryPassword({ actor, password }) {
    if (!actor?.isAdmin || actor.accountStatus !== 'active' || !['admin','superAdmin','rootSuperAdmin'].includes(actor.adminRole)) throw new AdminManagementError('forbidden', 403);
    if (!temporaryPasswordIsUsable(actor, this.d.now())) throw new AdminManagementError('temporary-password-expired', 409);
    if (typeof password !== 'string' || password.length < 8) throw new AdminManagementError('invalid-password', 400);
    await this.d.auth.updatePassword(actor.uid, password);
    await this.d.authority.completeTemporaryPassword(actor.uid);
    await this.d.auth.revokeOthers(actor.uid);
    return { uid: actor.uid, mustChangePassword: false };
  }
}
