import { assertMatchingEnvironment } from "../_shared/matching_environment.mjs";
import { newInstantMatchNotification } from '../_shared/instant_match_notification.ts';
import { createClient } from "npm:@supabase/supabase-js@2";

import {
  decodeDocument,
  documentId,
  FirestoreAdminClient,
  type FirestoreDocument,
  jsonResponse,
} from "../_shared/firebase_admin.ts";
import { readBoundedJsonObject } from "../_shared/edge_security.ts";

const minimumAccessTokenLength = 32;
const maximumAccessTokenLength = 8192;
const maximumRequestBodyBytes = 512;

const userIdPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const bookingIdPattern = /^[A-Za-z0-9_-]{6,128}$/;
const serviceIdPattern = /^[A-Za-z0-9_-]{1,64}$/;

const instantSearchLifetimeMs = 15 * 60 * 1000;
const presenceFreshnessMs = 75 * 1000;
const matchAuthorizationLifetimeMs = 75 * 1000;
const offerAuthorizationLifetimeMs = 10 * 1000;

const maximumPresenceRows = 1000;
const maximumMatchDocuments = 1000;
const maximumWritesPerCommit = 400;

const driverServiceId = "driver";
const driverLicenceCategories = new Set([
  "car_ltv",
  "htv",
  "psv",
  "other",
]);

type Action =
  | { action: "syncBookingMatches"; bookingId: string }
  | { action: "authorizeOffer"; bookingId: string };

type PresenceRow = {
  worker_id: string;
  service_id: string;
  latitude: number;
  longitude: number;
  updated_at: string;
  authorized_until: string;
};

type EligibleContext = {
  bookingId: string;
  booking: Record<string, unknown>;
  jobRequest: Record<string, unknown>;
  serviceId: string;
  radiusKm: number;
  distanceKm: number;
};

type SyncResult = {
  status: number;
  payload: Record<string, unknown>;
};

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return jsonResponse({ error: "Authentication required." }, 401);
  }

  const accessToken = authorization.substring("Bearer ".length);
  if (
    accessToken.length < minimumAccessTokenLength ||
    accessToken.length > maximumAccessTokenLength ||
    /\s/.test(accessToken)
  ) {
    return jsonResponse({ error: "Authentication required." }, 401);
  }

  try {
    const url = Deno.env.get("SUPABASE_URL")?.trim();
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")?.trim();
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim();

    if (!url || !anonKey || !serviceRoleKey) {
      return jsonResponse({ error: "Server configuration error." }, 500);
    }

    const callerClient = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const { data: userData, error: userError } = await callerClient.auth
      .getUser(accessToken);

    if (userError || !userData.user) {
      return jsonResponse({ error: "Invalid session." }, 401);
    }

    const callerId = userData.user.id.trim();
    if (!userIdPattern.test(callerId)) {
      return jsonResponse({ error: "Invalid session." }, 401);
    }

    const bodyResult = await readBoundedJsonObject(
      request,
      maximumRequestBodyBytes,
    );

    if (bodyResult.kind === "too-large") {
      return jsonResponse({ error: "Request body is too large." }, 413);
    }

    const action = parseAction(bodyResult);
    if (action == null) {
      return jsonResponse({ error: "Invalid request." }, 400);
    }

    assertMatchingEnvironment(url, Deno.env.get("FIREBASE_PROJECT_ID")?.trim());
    const firestore = new FirestoreAdminClient();
    const now = new Date();

    if (action.action === "syncBookingMatches") {
      const result = await syncBookingMatches({
        firestore,
        callerId,
        bookingId: action.bookingId,
        url,
        serviceRoleKey,
        now,
      });

      return jsonResponse(result.payload, result.status);
    }

    const workerContext = await loadWorkerContext({
      firestore,
      callerId,
      now,
    });

    if (workerContext == null) {
      await revokeOfferAuthorizationSafely(
        firestore,
        action.bookingId,
        callerId,
      );
      await revokeInstantMatchSafely(
        firestore,
        action.bookingId,
        callerId,
      );
      return workerAccessDenied();
    }

    const presence = await loadFreshPresenceForWorker({
      url,
      serviceRoleKey,
      callerId,
      allowedServiceIds: workerContext.serviceIds,
      now,
    });

    const context = await eligibleBookingContext({
      firestore,
      callerId,
      bookingId: action.bookingId,
      presence,
      now,
    });

    if (context == null) {
      await revokeOfferAuthorizationSafely(
        firestore,
        action.bookingId,
        callerId,
      );
      await revokeInstantMatchSafely(
        firestore,
        action.bookingId,
        callerId,
      );

      return jsonResponse(
        {
          authorized: false,
          error: "This Instant request is not available to you.",
        },
        403,
      );
    }

    const expiresAt = new Date(now.getTime() + offerAuthorizationLifetimeMs);
    const authorizationPath =
      `instant_offer_authorizations/${context.bookingId}_${callerId}`;

    await firestore.commit([
      firestore.updateWrite(authorizationPath, {
        bookingId: context.bookingId,
        workerId: callerId,
        serviceId: context.serviceId,
        bookingType: "instant",
        authorizedAt: now,
        expiresAt,
      }),
    ]);

    return jsonResponse({
      authorized: true,
      expiresAt: expiresAt.toISOString(),
    });
  } catch (error) {
    console.error("instant-worker-matching failed:", safeError(error));
    return jsonResponse(
      { error: "Instant worker matching is temporarily unavailable." },
      500,
    );
  }
});

async function syncBookingMatches({
  firestore,
  callerId,
  bookingId,
  url,
  serviceRoleKey,
  now,
}: {
  firestore: FirestoreAdminClient;
  callerId: string;
  bookingId: string;
  url: string;
  serviceRoleKey: string;
  now: Date;
}): Promise<SyncResult> {
  if (!bookingIdPattern.test(bookingId)) {
    return { status: 400, payload: { error: "Invalid booking." } };
  }

  const bookingDocument = await firestore.getDocument(`bookings/${bookingId}`);
  if (bookingDocument == null) {
    await expireBookingMatches(firestore, bookingId);
    return { status: 404, payload: { error: "Booking not found." } };
  }

  const booking = decodeDocument(bookingDocument);
  if (text(booking.customerId) !== callerId) {
    return { status: 403, payload: { error: "Booking access denied." } };
  }

  if (
    text(booking.bookingType) !== "instant" ||
    text(booking.status) !== "searching"
  ) {
    await expireBookingMatches(firestore, bookingId);
    return { status: 200, payload: { active: false } };
  }

  const searchingAt = dateValue(booking.searchingAt) ??
    dateValue(booking.createdAt);

  if (searchingAt == null) {
    await expireBookingMatches(firestore, bookingId);
    return {
      status: 409,
      payload: { error: "Booking search timestamp is unavailable." },
    };
  }

  const elapsedMs = now.getTime() - searchingAt.getTime();
  if (elapsedMs < 0 || elapsedMs >= instantSearchLifetimeMs) {
    await expireBookingMatches(firestore, bookingId);
    return { status: 200, payload: { active: false } };
  }

  const serviceId = text(booking.serviceId);
  const customerLatitude = finiteNumber(booking.latitude);
  const customerLongitude = finiteNumber(booking.longitude);

  if (
    serviceId == null ||
    !serviceIdPattern.test(serviceId) ||
    customerLatitude == null ||
    customerLongitude == null ||
    !validCoordinate(customerLatitude, customerLongitude)
  ) {
    await expireBookingMatches(firestore, bookingId);
    return {
      status: 409,
      payload: { error: "Instant matching information is unavailable." },
    };
  }

  const jobRequestDocument = await firestore.getDocument(
    `job_requests/${bookingId}`,
  );

  if (jobRequestDocument == null) {
    await expireBookingMatches(firestore, bookingId);
    return {
      status: 409,
      payload: { error: "Service request is unavailable." },
    };
  }

  const jobRequest = decodeDocument(jobRequestDocument);
  if (
    text(jobRequest.bookingId) !== bookingId ||
    text(jobRequest.status) !== "searching" ||
    text(jobRequest.bookingType) !== "instant" ||
    text(jobRequest.serviceId) !== serviceId
  ) {
    await expireBookingMatches(firestore, bookingId);
    return { status: 200, payload: { active: false } };
  }

  const radiusKm = instantRadiusKm(elapsedMs);
  const targetWorkerId = text(jobRequest.targetWorkerId) ??
    text(booking.targetWorkerId);

  const presence = await loadFreshPresenceForService({
    url,
    serviceRoleKey,
    serviceId,
    now,
  });

  const eligibleWorkerIds = new Set<string>();
  const coarseDistances = new Map<string, number>();

  for (const row of presence) {
    if (
      row.worker_id === callerId ||
      (targetWorkerId != null && row.worker_id !== targetWorkerId)
    ) {
      continue;
    }

    const distanceKm = haversineKm(
      customerLatitude,
      customerLongitude,
      row.latitude,
      row.longitude,
    );

    if (Number.isFinite(distanceKm) && distanceKm <= radiusKm) {
      eligibleWorkerIds.add(row.worker_id);
      coarseDistances.set(row.worker_id, Math.max(0.5, Math.ceil(distanceKm * 2) / 2));
    }
  }

  const searchDeadline = new Date(
    searchingAt.getTime() + instantSearchLifetimeMs,
  );
  const requestedValidUntil = new Date(
    now.getTime() + matchAuthorizationLifetimeMs,
  );
  const validUntil = new Date(
    Math.min(searchDeadline.getTime(), requestedValidUntil.getTime()),
  );

  const existingMatches = await listBookingMatchDocuments(
    firestore,
    bookingId,
  );

  const writes: Record<string, unknown>[] = [];
  const sanitized = sanitizeJobRequest(bookingId, jobRequest);

  const previouslyMatched = new Set(existingMatches.map((document) =>
    text(decodeDocument(document).workerId)));
  for (const workerId of eligibleWorkerIds) {
    if (!previouslyMatched.has(workerId)) {
      const notification = await newInstantMatchNotification(
        firestore, bookingId, workerId, callerId,
        text(jobRequest.serviceName) ?? 'Service',
      );
      // Queue before the match write, so a failed chunk cannot leave a match
      // that permanently skips its notification on subsequent renewals.
      if (notification) writes.push(notification);
    }
    writes.push(
      firestore.updateWrite(
        `instant_worker_matches/${bookingId}_${workerId}`,
        {
          ...sanitized,
          workerId,
          distanceKm: coarseDistances.get(workerId),
          matchedAt: now,
          validUntil,
        },
      ),
    );
  }

  for (const existing of existingMatches) {
    const existingData = decodeDocument(existing);
    const existingWorkerId = text(existingData.workerId);

    if (
      existingWorkerId == null ||
      !eligibleWorkerIds.has(existingWorkerId)
    ) {
      writes.push(
        firestore.deleteWrite(
          `instant_worker_matches/${documentId(existing)}`,
        ),
      );
    }
  }

  await commitInChunks(firestore, writes);

  return {
    status: 200,
    payload: {
      active: true,
      radiusKm,
      validUntil: validUntil.toISOString(),
    },
  };
}

async function loadWorkerContext({
  firestore,
  callerId,
  now,
}: {
  firestore: FirestoreAdminClient;
  callerId: string;
  now: Date;
}): Promise<{ serviceIds: string[] } | null> {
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
    return null;
  }

  const worker = decodeDocument(workerDocument);

  if (
    text(worker.role) !== "worker" ||
    worker.workerProfileComplete !== true ||
    text(worker.verificationStatus) !== "approved" ||
    text(worker.accountStatus) !== "active"
  ) {
    return null;
  }

  const activeBookingId = activeBookingGuardDocument
    ? text(decodeDocument(activeBookingGuardDocument).bookingId)
    : null;

  const activeJobId = activeJobGuardDocument
    ? text(decodeDocument(activeJobGuardDocument).bookingId)
    : null;

  if (activeBookingId || activeJobId) {
    return null;
  }

  const profileServiceIds = approvedServices(worker.servicesProvided);

  const serviceIds = await filterAuthorizedServicesForWorker({
    firestore,
    workerId: callerId,
    serviceIds: profileServiceIds,
    now,
  });

  return serviceIds.length === 0 ? null : { serviceIds };
}

async function loadFreshPresenceForService({
  url,
  serviceRoleKey,
  serviceId,
  now,
}: {
  url: string;
  serviceRoleKey: string;
  serviceId: string;
  now: Date;
}): Promise<PresenceRow[]> {
  const admin = createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data, error } = await admin
    .from("worker_discovery_presence")
    .select(
      "worker_id,service_id,latitude,longitude,updated_at,authorized_until",
    )
    .eq("service_id", serviceId)
    .limit(maximumPresenceRows);

  if (error || !Array.isArray(data)) {
    throw new Error("Unable to read worker discovery presence.");
  }

  const result: PresenceRow[] = [];

  for (const raw of data) {
    const workerId = text(raw?.worker_id);
    const rowServiceId = text(raw?.service_id);
    const latitude = finiteNumber(raw?.latitude);
    const longitude = finiteNumber(raw?.longitude);
    const updatedAt = dateValue(raw?.updated_at);
    const authorizedUntil = dateValue(raw?.authorized_until);

    if (
      workerId == null ||
      !userIdPattern.test(workerId) ||
      rowServiceId !== serviceId ||
      latitude == null ||
      longitude == null ||
      !validCoordinate(latitude, longitude) ||
      updatedAt == null ||
      authorizedUntil == null ||
      now.getTime() - updatedAt.getTime() > presenceFreshnessMs ||
      authorizedUntil.getTime() <= now.getTime()
    ) {
      continue;
    }

    result.push({
      worker_id: workerId,
      service_id: rowServiceId,
      latitude,
      longitude,
      updated_at: updatedAt.toISOString(),
      authorized_until: authorizedUntil.toISOString(),
    });
  }

  return result;
}

async function loadFreshPresenceForWorker({
  url,
  serviceRoleKey,
  callerId,
  allowedServiceIds,
  now,
}: {
  url: string;
  serviceRoleKey: string;
  callerId: string;
  allowedServiceIds: string[];
  now: Date;
}): Promise<Map<string, PresenceRow>> {
  const admin = createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data, error } = await admin
    .from("worker_discovery_presence")
    .select(
      "worker_id,service_id,latitude,longitude,updated_at,authorized_until",
    )
    .eq("worker_id", callerId);

  if (error || !Array.isArray(data)) {
    throw new Error("Unable to read worker discovery presence.");
  }

  const allowed = new Set(allowedServiceIds);
  const result = new Map<string, PresenceRow>();

  for (const raw of data) {
    const workerId = text(raw?.worker_id);
    const serviceId = text(raw?.service_id);
    const latitude = finiteNumber(raw?.latitude);
    const longitude = finiteNumber(raw?.longitude);
    const updatedAt = dateValue(raw?.updated_at);
    const authorizedUntil = dateValue(raw?.authorized_until);

    if (
      workerId !== callerId ||
      serviceId == null ||
      !allowed.has(serviceId) ||
      latitude == null ||
      longitude == null ||
      !validCoordinate(latitude, longitude) ||
      updatedAt == null ||
      authorizedUntil == null ||
      now.getTime() - updatedAt.getTime() > presenceFreshnessMs ||
      authorizedUntil.getTime() <= now.getTime()
    ) {
      continue;
    }

    result.set(serviceId, {
      worker_id: callerId,
      service_id: serviceId,
      latitude,
      longitude,
      updated_at: updatedAt.toISOString(),
      authorized_until: authorizedUntil.toISOString(),
    });
  }

  return result;
}

async function eligibleBookingContext({
  firestore,
  callerId,
  bookingId,
  presence,
  now,
}: {
  firestore: FirestoreAdminClient;
  callerId: string;
  bookingId: string;
  presence: Map<string, PresenceRow>;
  now: Date;
}): Promise<EligibleContext | null> {
  if (!bookingIdPattern.test(bookingId)) {
    return null;
  }

  const bookingDocument = await firestore.getDocument(`bookings/${bookingId}`);
  if (bookingDocument == null) {
    return null;
  }

  const booking = decodeDocument(bookingDocument);
  const serviceId = text(booking.serviceId);

  if (serviceId == null) {
    return null;
  }

  return eligibleBookingContextFromBooking({
    firestore,
    callerId,
    bookingId,
    booking,
    serviceId,
    presence,
    now,
  });
}

async function eligibleBookingContextFromBooking({
  firestore,
  callerId,
  bookingId,
  booking,
  serviceId,
  presence,
  now,
}: {
  firestore: FirestoreAdminClient;
  callerId: string;
  bookingId: string;
  booking: Record<string, unknown>;
  serviceId: string;
  presence: Map<string, PresenceRow>;
  now: Date;
}): Promise<EligibleContext | null> {
  const workerPresence = presence.get(serviceId);
  const targetWorkerId = text(booking.targetWorkerId);

  if (
    workerPresence == null ||
    text(booking.bookingType) !== "instant" ||
    text(booking.status) !== "searching" ||
    text(booking.customerId) === callerId ||
    (targetWorkerId != null && targetWorkerId !== callerId)
  ) {
    return null;
  }

  const searchingAt = dateValue(booking.searchingAt) ??
    dateValue(booking.createdAt);

  if (searchingAt == null) {
    return null;
  }

  const elapsedMs = now.getTime() - searchingAt.getTime();
  if (elapsedMs < 0 || elapsedMs >= instantSearchLifetimeMs) {
    return null;
  }

  const customerLatitude = finiteNumber(booking.latitude);
  const customerLongitude = finiteNumber(booking.longitude);

  if (
    customerLatitude == null ||
    customerLongitude == null ||
    !validCoordinate(customerLatitude, customerLongitude)
  ) {
    return null;
  }

  const radiusKm = instantRadiusKm(elapsedMs);
  const distanceKm = haversineKm(
    customerLatitude,
    customerLongitude,
    workerPresence.latitude,
    workerPresence.longitude,
  );

  if (!Number.isFinite(distanceKm) || distanceKm > radiusKm) {
    return null;
  }

  const jobRequestDocument = await firestore.getDocument(
    `job_requests/${bookingId}`,
  );

  if (jobRequestDocument == null) {
    return null;
  }

  const jobRequest = decodeDocument(jobRequestDocument);

  if (
    text(jobRequest.bookingId) !== bookingId ||
    text(jobRequest.status) !== "searching" ||
    text(jobRequest.bookingType) !== "instant" ||
    text(jobRequest.serviceId) !== serviceId
  ) {
    return null;
  }

  const requestTargetWorkerId = text(jobRequest.targetWorkerId);
  if (
    requestTargetWorkerId != null &&
    requestTargetWorkerId !== callerId
  ) {
    return null;
  }

  return {
    bookingId,
    booking,
    jobRequest,
    serviceId,
    radiusKm,
    distanceKm,
  };
}

async function listBookingMatchDocuments(
  firestore: FirestoreAdminClient,
  bookingId: string,
): Promise<FirestoreDocument[]> {
  return await firestore.runQuery({
    from: [{ collectionId: "instant_worker_matches" }],
    where: {
      fieldFilter: {
        field: { fieldPath: "bookingId" },
        op: "EQUAL",
        value: { stringValue: bookingId },
      },
    },
    limit: maximumMatchDocuments,
  });
}

async function expireBookingMatches(
  firestore: FirestoreAdminClient,
  bookingId: string,
): Promise<void> {
  if (!bookingIdPattern.test(bookingId)) {
    return;
  }

  const existing = await listBookingMatchDocuments(firestore, bookingId);
  await commitInChunks(
    firestore,
    existing.map((document) =>
      firestore.deleteWrite(
        `instant_worker_matches/${documentId(document)}`,
      )
    ),
  );
}

async function commitInChunks(
  firestore: FirestoreAdminClient,
  writes: Record<string, unknown>[],
): Promise<void> {
  for (let index = 0; index < writes.length; index += maximumWritesPerCommit) {
    await firestore.commit(
      writes.slice(index, index + maximumWritesPerCommit),
    );
  }
}

function sanitizeJobRequest(
  bookingId: string,
  request: Record<string, unknown>,
): Record<string, unknown> {
  return {
    id: bookingId,
    bookingId,
    serviceId: text(request.serviceId) ?? "",
    serviceName: text(request.serviceName) ?? "Service",
    bookingType: "instant",
    status: "searching",
    description: text(request.description),
    durationHours: integer(request.durationHours),
    customerHourlyRate: integer(request.customerHourlyRate),
    customerTradeOffer: integer(request.customerTradeOffer),
    tradeRequestType: text(request.tradeRequestType),
    cookPeopleCount: integer(request.cookPeopleCount),
    customerCookOffer: integer(request.customerCookOffer),
    driverTripType: text(request.driverTripType),
    driverVehicleType: text(request.driverVehicleType),
    driverTransmission: text(request.driverTransmission),
    driverDurationHours: integer(request.driverDurationHours),
    driverDrivingDays: integer(request.driverDrivingDays),
    customerDriverOffer: integer(request.customerDriverOffer),
    targetWorkerId: text(request.targetWorkerId),
    createdAt: dateValue(request.createdAt) ?? new Date(0),
  };
}

function instantRadiusKm(elapsedMs: number): number {
  if (elapsedMs < 15_000) return 0.5;
  if (elapsedMs < 30_000) return 1;
  if (elapsedMs < 45_000) return 2;
  if (elapsedMs < 60_000) return 3;
  if (elapsedMs < 75_000) return 4;
  if (elapsedMs < 90_000) return 5;
  return 6;
}

function haversineKm(
  latitudeA: number,
  longitudeA: number,
  latitudeB: number,
  longitudeB: number,
): number {
  const radians = (degrees: number) => degrees * Math.PI / 180;
  const earthRadiusKm = 6371.0088;

  const deltaLatitude = radians(latitudeB - latitudeA);
  const deltaLongitude = radians(longitudeB - longitudeA);
  const firstLatitude = radians(latitudeA);
  const secondLatitude = radians(latitudeB);

  const sinLatitude = Math.sin(deltaLatitude / 2);
  const sinLongitude = Math.sin(deltaLongitude / 2);

  const a = sinLatitude * sinLatitude +
    Math.cos(firstLatitude) *
      Math.cos(secondLatitude) *
      sinLongitude *
      sinLongitude;

  return earthRadiusKm * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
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
    return serviceIds.filter((serviceId) => serviceId !== driverServiceId);
  }

  const evidence = decodeDocument(evidenceDocument);

  return validDriverLicenceEvidence(evidence, workerId, now)
    ? serviceIds
    : serviceIds.filter((serviceId) => serviceId !== driverServiceId);
}

function validDriverLicenceEvidence(
  evidence: Record<string, unknown>,
  workerId: string,
  now: Date,
): boolean {
  const expiry = text(evidence.drivingLicenseExpiry);
  const expiryMilliseconds = expiry == null ? Number.NaN : Date.parse(expiry);

  return (
    evidence.workerId === workerId &&
    text(evidence.drivingLicenseStoragePath) ===
      `worker_verification/${workerId}/driving_license.jpg` &&
    driverLicenceCategories.has(
      text(evidence.drivingLicenseCategory) ?? "",
    ) &&
    Number.isFinite(expiryMilliseconds) &&
    expiryMilliseconds > now.getTime()
  );
}

async function revokeOfferAuthorizationSafely(
  firestore: FirestoreAdminClient,
  bookingId: string,
  workerId: string,
): Promise<void> {
  if (!bookingIdPattern.test(bookingId) || !userIdPattern.test(workerId)) {
    return;
  }

  try {
    await firestore.deleteDocument(
      `instant_offer_authorizations/${bookingId}_${workerId}`,
    );
  } catch (_) {
    // Authorization is intentionally very short-lived; expiry is fail-closed.
  }
}

async function revokeInstantMatchSafely(
  firestore: FirestoreAdminClient,
  bookingId: string,
  workerId: string,
): Promise<void> {
  if (!bookingIdPattern.test(bookingId) || !userIdPattern.test(workerId)) {
    return;
  }

  try {
    await firestore.deleteDocument(
      `instant_worker_matches/${bookingId}_${workerId}`,
    );
  } catch (_) {
    // Match leases expire quickly if best-effort cleanup cannot be persisted.
  }
}

function parseAction(
  bodyResult:
    | { kind: "ok"; body: Record<string, unknown> }
    | { kind: "invalid" }
    | { kind: "too-large" },
): Action | null {
  if (bodyResult.kind !== "ok") {
    return null;
  }

  const body = bodyResult.body;
  const action = text(body.action);

  if (
    (action === "syncBookingMatches" || action === "authorizeOffer") &&
    Object.keys(body).length === 2 &&
    typeof body.bookingId === "string"
  ) {
    const bookingId = body.bookingId.trim();
    if (bookingIdPattern.test(bookingId)) {
      return { action, bookingId };
    }
  }

  return null;
}

function approvedServices(value: unknown): string[] {
  if (!Array.isArray(value) || value.length === 0 || value.length > 16) {
    return [];
  }

  const services = value
    .filter((item): item is string => typeof item === "string")
    .map((item) => item.trim())
    .filter((item) => serviceIdPattern.test(item));

  if (services.length !== value.length) {
    return [];
  }

  return [...new Set(services)];
}

function text(value: unknown): string | null {
  return typeof value === "string" && value.trim() ? value.trim() : null;
}

function integer(value: unknown): number | null {
  return typeof value === "number" && Number.isInteger(value) ? value : null;
}

function finiteNumber(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

function dateValue(value: unknown): Date | null {
  if (value instanceof Date && Number.isFinite(value.getTime())) {
    return value;
  }

  if (typeof value !== "string") {
    return null;
  }

  const milliseconds = Date.parse(value);
  return Number.isFinite(milliseconds) ? new Date(milliseconds) : null;
}

function validCoordinate(latitude: number, longitude: number): boolean {
  return (
    latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180
  );
}

function workerAccessDenied(): Response {
  return jsonResponse({ error: "Approved worker access required." }, 403);
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : "Unknown server error";
}
