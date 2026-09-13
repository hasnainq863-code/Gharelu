import {
  AdminManagementError,
  explicitActiveAdministrator,
  normalizePakistaniPhone,
  protectRoot,
  requireManager,
} from './core.mjs';

export class PersistentTicketAdapter {
  constructor(client, sha256) {
    this.client = client;
    this.sha256 = sha256;
  }

  async consume(ticket, actorUid, action, targetUid = null) {
    if (typeof ticket !== 'string' || ticket.length !== 64) {
      throw new AdminManagementError('reauth-required', 401);
    }
    const { data, error } = await this.client.rpc(
      'servly_consume_admin_reauth_ticket',
      {
        intended_hash: await this.sha256(ticket),
        intended_actor: actorUid,
        intended_action: action,
        intended_target: targetUid,
      },
    );
    if (error || data !== true) {
      throw new AdminManagementError('reauth-required', 401);
    }
  }
}

export class SupabaseAdminAuthAdapter {
  constructor(client) {
    this.client = client;
  }

  async findByPhone(value) {
    const phone = normalizePakistaniPhone(value);
    if (!phone) return null;
    for (let page = 1; page <= 100; page += 1) {
      const { data, error } = await this.client.auth.admin.listUsers({
        page,
        perPage: 1000,
      });
      if (error) throw new Error('Auth lookup failed.');
      const match = data.users.find(
        (user) => normalizePakistaniPhone(user.phone) === phone,
      );
      if (match || data.users.length < 1000) return match ?? null;
    }
    throw new Error('Auth lookup exceeded safe page limit.');
  }

  async create({ phone, password }) {
    const { data, error } = await this.client.auth.admin.createUser({
      phone,
      password,
      phone_confirm: true,
    });
    if (error || !data.user) throw new Error('Auth account creation failed.');
    return data.user;
  }

  async updatePassword(uid, password) {
    const { error } = await this.client.auth.admin.updateUserById(uid, {
      password,
    });
    if (error) throw new Error('Auth password update failed.');
  }

  async delete(uid) {
    const { error } = await this.client.auth.admin.deleteUser(uid, false);
    if (error) throw new Error('Auth account cleanup failed.');
  }

  async disable(uid) {
    const { error } = await this.client.auth.admin.updateUserById(uid, {
      ban_duration: '876000h',
    });
    if (error) throw new Error('Auth account disable failed.');
  }

  async revoke(uid) {
    const { data, error } = await this.client.rpc(
      'servly_revoke_user_sessions',
      { intended_user: uid },
    );
    if (error || data !== true) throw new Error('Session revocation failed.');
  }

  async revokeOthers(uid) {
    await this.revoke(uid);
  }
}

export class FirestoreAdminAuthorityAdapter {
  constructor(firestore, { now = () => new Date(), randomId = () => crypto.randomUUID() } = {}) {
    this.firestore = firestore;
    this.now = now;
    this.randomId = randomId;
  }

  async getUser(uid) {
    const document = await this.firestore.getDocument(`users/${uid}`);
    return document ? { uid, ...this.decode(document) } : null;
  }

  async commitProvision(input) {
    await this.#roleTransaction({
      ...input,
      expectedRole: null,
      expectedAdmin: false,
      isAdmin: true,
      action: input.role === 'superAdmin' ? 'superAdminAdded' : 'adminAdded',
      provisionPhone: input.phone,
      mustChangePassword: input.mustChangePassword,
      temporaryPasswordExpiresAt: input.temporaryPasswordExpiresAt,
    });
  }

  async commitRole(input) {
    await this.#roleTransaction(input);
  }

  async commitPasswordReset(input) {
    await this.#transactionalMutation({
      actor: input.actor,
      targetUid: input.targetUid,
      validate: (target) => {
        protectRoot(target, 'reset-password');
        if (!target?.isAdmin || target.accountStatus !== 'active') {
          throw new AdminManagementError('target-not-active-admin', 409);
        }
      },
      values: {
        mustChangePassword: true,
        temporaryPasswordExpiresAt: input.temporaryPasswordExpiresAt,
        adminSecurityUpdatedAt: this.now(),
        adminSecurityUpdatedBy: input.actor.uid,
      },
      action: input.action,
      metadata: { previousRole: null, newRole: targetRoleMarker },
    });
  }

  async completeTemporaryPassword(uid) {
    const actor = await this.getUser(uid);
    await this.#transactionalMutation({
      actor,
      targetUid: uid,
      allowSelf: true,
      validate: (target) => {
        if (!target?.isAdmin || target.accountStatus !== 'active' || target.mustChangePassword !== true) {
          throw new AdminManagementError('temporary-password-not-required', 409);
        }
      },
      values: {
        mustChangePassword: false,
        temporaryPasswordExpiresAt: null,
        adminSecurityUpdatedAt: this.now(),
        adminSecurityUpdatedBy: uid,
      },
      action: 'adminTemporaryPasswordCompleted',
      metadata: {},
    });
  }

  async removePrivilege(uid) {
    const document = await this.firestore.getDocument(`users/${uid}`);
    if (!document) return;
    await this.firestore.commit([
      this.firestore.updateWrite(`users/${uid}`, {
        isAdmin: false,
        adminRole: null,
        mustChangePassword: false,
        temporaryPasswordExpiresAt: null,
        adminSecurityUpdatedAt: this.now(),
      }, { updateTime: document.updateTime }),
    ]);
  }

  async #roleTransaction(input) {
    const role = input.role ?? null;
    await this.#transactionalMutation({
      actor: input.actor,
      targetUid: input.targetUid,
      allowMissingTarget: input.provisionPhone != null,
      validate: (target) => {
        protectRoot(target, 'role-change');
        if (input.provisionPhone != null) {
          if (target) throw new AdminManagementError('account-exists', 409);
          return;
        }
        if (!target) throw new AdminManagementError('target-not-found', 404);
        if (target.accountStatus !== 'active') throw new AdminManagementError('target-not-active', 409);
        if ((target.adminRole ?? null) !== (input.expectedRole ?? null)) {
          throw new AdminManagementError('stale-role', 409);
        }
      },
      values: {
        ...(input.provisionPhone != null ? {
          uid: input.targetUid,
          phone: input.provisionPhone,
          accountStatus: 'active',
          role: 'customer',
          createdAt: this.now(),
        } : {}),
        isAdmin: input.isAdmin,
        adminRole: role,
        ...(input.clearTemporaryPassword ? {
          mustChangePassword: false,
          temporaryPasswordExpiresAt: null,
        } : input.mustChangePassword != null ? {
          mustChangePassword: input.mustChangePassword,
          temporaryPasswordExpiresAt: input.temporaryPasswordExpiresAt,
        } : {}),
        adminSecurityUpdatedAt: this.now(),
        adminSecurityUpdatedBy: input.actor.uid,
      },
      action: input.action,
      metadata: { previousRole: input.expectedRole ?? null, newRole: role },
    });
  }

  async #transactionalMutation({ actor, targetUid, validate, values, action, metadata, allowSelf = false }) {
    if (!allowSelf) requireManager(actor);
    const transaction = await this.firestore.beginTransaction();
    const documents = await this.firestore.batchGet(
      [`users/${actor.uid}`, `users/${targetUid}`],
      transaction,
    );
    const actorDocument = documents.get(`users/${actor.uid}`);
    const targetDocument = documents.get(`users/${targetUid}`);
    const currentActor = actorDocument ? { uid: actor.uid, ...this.decode(actorDocument) } : null;
    if (allowSelf) {
      if (!explicitActiveAdministrator(currentActor)) {
        throw new AdminManagementError('forbidden', 403);
      }
    } else {
      requireManager(currentActor);
    }
    const target = targetDocument ? { uid: targetUid, ...this.decode(targetDocument) } : null;
    validate(target);
    const timestamp = this.now();
    const auditId = this.randomId();
    const targetWrite = this.firestore.updateWrite(`users/${targetUid}`, values,
      targetDocument?.updateTime ? { updateTime: targetDocument.updateTime } : {});
    await this.firestore.commitTransaction(transaction, [
      targetWrite,
      this.firestore.updateWrite(`admin_audit_logs/${auditId}`, {
        adminId: currentActor.uid,
        actorRole: currentActor.adminRole,
        action,
        targetType: 'administrator',
        targetId: targetUid,
        metadata,
        createdAt: timestamp,
      }),
    ]);
  }

  decode(document) {
    return Object.fromEntries(Object.entries(document.fields ?? {}).map(([key, value]) => [key, decodeFirestoreValue(value)]));
  }
}

const targetRoleMarker = 'passwordResetRequired';

function decodeFirestoreValue(value) {
  if (value == null || 'nullValue' in value) return null;
  if ('booleanValue' in value) return value.booleanValue;
  if ('integerValue' in value) return Number(value.integerValue);
  if ('doubleValue' in value) return value.doubleValue;
  if ('timestampValue' in value) return value.timestampValue;
  if ('stringValue' in value) return value.stringValue;
  if ('arrayValue' in value) return (value.arrayValue.values ?? []).map(decodeFirestoreValue);
  return Object.fromEntries(Object.entries(value.mapValue?.fields ?? {}).map(([key, item]) => [key, decodeFirestoreValue(item)]));
}
