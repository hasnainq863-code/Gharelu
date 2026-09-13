import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
} from '../_shared/firebase_admin.ts';
import { readBoundedJsonObject } from '../_shared/edge_security.ts';

const minimumAccessTokenLength = 32;
const maximumAccessTokenLength = 8192;
const maximumRequestBodyBytes = 256;
const authorizationLifetimeMs = 12 * 60 * 1000;
const userIdPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const serviceIdPattern = /^[A-Za-z0-9_-]{1,64}$/;
const driverServiceId = 'driver';
const driverLicenceCategories = new Set([
  'car_ltv',
  'htv',
  'psv',
  'other',
]);

Deno.serve(async (request) => {
  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  const authorization = request.headers.get('Authorization');
  if (!authorization?.startsWith('Bearer ')) {
    return jsonResponse({ error: 'Authentication required.' }, 401);
  }

  const accessToken = authorization.substring('Bearer '.length);
  if (
    accessToken.length < minimumAccessTokenLength ||
    accessToken.length > maximumAccessTokenLength ||
    /\s/.test(accessToken)
  ) {
    return jsonResponse({ error: 'Authentication required.' }, 401);
  }

  try {
    const url = Deno.env.get('SUPABASE_URL')?.trim();
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')?.trim();
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();

    if (!url || !anonKey || !serviceRoleKey) {
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }

    const callerClient = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const { data: userData, error: userError } =
      await callerClient.auth.getUser(accessToken);

    if (userError || !userData.user) {
      return jsonResponse({ error: 'Invalid session.' }, 401);
    }

    const callerId = userData.user.id.trim();
    if (!userIdPattern.test(callerId)) {
      return jsonResponse({ error: 'Invalid session.' }, 401);
    }

    const bodyResult = await readBoundedJsonObject(
      request,
      maximumRequestBodyBytes,
    );

    if (bodyResult.kind === 'too-large') {
      return jsonResponse({ error: 'Request body is too large.' }, 413);
    }

    if (
      bodyResult.kind !== 'ok' ||
      Object.keys(bodyResult.body).length !== 1 ||
      typeof bodyResult.body.active !== 'boolean'
    ) {
      return jsonResponse({ error: 'Invalid request.' }, 400);
    }

    const active = bodyResult.body.active;
    const admin = createClient(url, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    if (!active) {
      await syncAuthorization(admin, callerId, [], new Date(), false);
      return jsonResponse({ active: false });
    }

    const firestore = new FirestoreAdminClient();
    const [
      workerDocument,
      activeBookingGuardDocument,
      activeJobGuardDocument,
    ] = await Promise.all([
      firestore.getDocument(`users/${callerId}`),
      firestore.getDocument(`active_booking_guards/${callerId}`),
      firestore.getDocument(`active_job_guards/${callerId}`),
    ]);

    if (workerDocument == null) {
      await revokeSafely(admin, callerId);
      return workerAccessDenied();
    }

    const worker = decodeDocument(workerDocument);

    if (
      text(worker.role) !== 'worker' ||
      worker.workerProfileComplete !== true ||
      text(worker.verificationStatus) !== 'approved' ||
      text(worker.accountStatus) !== 'active'
    ) {
      await revokeSafely(admin, callerId);
      return workerAccessDenied();
    }

    const activeBookingId = activeBookingGuardDocument
      ? text(decodeDocument(activeBookingGuardDocument).bookingId)
      : null;
    const activeJobId = activeJobGuardDocument
      ? text(decodeDocument(activeJobGuardDocument).bookingId)
      : null;
    if (activeBookingId || activeJobId) {
      await revokeSafely(admin, callerId);
      return workerAccessDenied();
    }

    const profileServiceIds = approvedServices(worker.servicesProvided);

    const serviceIds = await filterAuthorizedServicesForWorker({
      firestore,
      workerId: callerId,
      serviceIds: profileServiceIds,
      now: new Date(),
    });
    if (serviceIds.length === 0) {
      await revokeSafely(admin, callerId);
      return workerAccessDenied();
    }

    const authorizedUntil = new Date(Date.now() + authorizationLifetimeMs);

    await syncAuthorization(
      admin,
      callerId,
      serviceIds,
      authorizedUntil,
      true,
    );

    return jsonResponse({
      active: true,
      serviceIds,
      authorizedUntil: authorizedUntil.toISOString(),
    });
  } catch (error) {
    console.error(
      'sync-worker-discovery-authorization failed:',
      safeError(error),
    );
    return jsonResponse(
      { error: 'Worker discovery authorization is unavailable.' },
      500,
    );
  }
});

async function syncAuthorization(
  admin: ReturnType<typeof createClient>,
  workerId: string,
  serviceIds: string[],
  authorizedUntil: Date,
  active: boolean,
): Promise<void> {
  const { data, error } = await admin.rpc(
    'servly_sync_worker_discovery_authorization',
    {
      target_worker_id: workerId,
      target_service_ids: serviceIds,
      target_authorized_until: authorizedUntil.toISOString(),
      target_active: active,
    },
  );

  if (error || data !== true) {
    throw new Error('Unable to synchronize worker discovery authorization.');
  }
}

async function revokeSafely(
  admin: ReturnType<typeof createClient>,
  workerId: string,
): Promise<void> {
  try {
    await syncAuthorization(admin, workerId, [], new Date(), false);
  } catch (_) {
    // Authorization expiry and stale-read filtering remain the fail-closed
    // fallback if a best-effort revocation cannot be persisted.
  }
}

async function filterAuthorizedServicesForWorker({
  firestore,
  workerId,
  serviceIds,
  now,
}: {
  firestore: FirestoreAdminClient;
  workerId: string;
  serviceIds: string[];
  now: Date;
}): Promise<string[]> {
  if (!serviceIds.includes(driverServiceId)) {
    return serviceIds;
  }

  const evidenceDocument = await firestore.getDocument(
    `worker_verifications/${workerId}`,
  );

  if (evidenceDocument == null) {
    return serviceIds.filter(
      (serviceId) => serviceId !== driverServiceId,
    );
  }

  const evidence = decodeDocument(evidenceDocument);

  return validDriverLicenceEvidence(
    evidence,
    workerId,
    now,
  )
    ? serviceIds
    : serviceIds.filter(
        (serviceId) => serviceId !== driverServiceId,
      );
}

function validDriverLicenceEvidence(
  evidence: Record<string, unknown>,
  workerId: string,
  now: Date,
): boolean {
  const expiry = text(evidence.drivingLicenseExpiry);

  const expiryMilliseconds =
    expiry == null
      ? Number.NaN
      : Date.parse(expiry);

  return (
    evidence.workerId === workerId &&
    text(evidence.drivingLicenseStoragePath) ===
      `worker_verification/${workerId}/driving_license.jpg` &&
    driverLicenceCategories.has(
      text(evidence.drivingLicenseCategory) ?? '',
    ) &&
    Number.isFinite(expiryMilliseconds) &&
    expiryMilliseconds > now.getTime()
  );
}

function approvedServices(value: unknown): string[] {
  if (!Array.isArray(value) || value.length === 0 || value.length > 16) {
    return [];
  }

  const services = value
    .filter((item): item is string => typeof item === 'string')
    .map((item) => item.trim())
    .filter((item) => serviceIdPattern.test(item));

  if (services.length !== value.length) {
    return [];
  }

  return [...new Set(services)];
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function workerAccessDenied(): Response {
  return jsonResponse({ error: 'Approved worker access required.' }, 403);
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
