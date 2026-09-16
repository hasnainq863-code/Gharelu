import { assertMatchingEnvironment } from "../_shared/matching_environment.mjs";
import { newInstantMatchNotification } from '../_shared/instant_match_notification.ts';
import { createClient } from "npm:@supabase/supabase-js@2";

import {
  decodeDocument,
  documentId,
  FirestoreAdminClient,
  type FirestoreDocument,
  jsonResponse,
  verifyCronRequest,
} from "../_shared/firebase_admin.ts";

const bookingIdPattern = /^[A-Za-z0-9_-]{6,128}$/;
const serviceIdPattern = /^[A-Za-z0-9_-]{1,64}$/;
const userIdPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

const instantSearchLifetimeMs = 15 * 60 * 1000;
const presenceFreshnessMs = 75 * 1000;
const matchAuthorizationLifetimeMs = 75 * 1000;

const bookingBatchLimit = 100;
const maximumPresenceRows = 1000;
const maximumMatchDocuments = 1000;
const maximumWritesPerCommit = 400;

type PresenceRow = {
  worker_id: string;
  service_id: string;
  latitude: number;
  longitude: number;
  updated_at: string;
  authorized_until: string;
};

type MatchMaintenanceResult = {
  active: boolean;
  upserts: number;
  deletes: number;
};

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  if (!verifyCronRequest(request)) {
    return jsonResponse({ error: "Unauthorized." }, 401);
  }

  try {
    const url = Deno.env.get("SUPABASE_URL")?.trim();
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim();

    if (!url || !serviceRoleKey) {
      return jsonResponse({ error: "Server configuration error." }, 500);
    }

    assertMatchingEnvironment(url, Deno.env.get("FIREBASE_PROJECT_ID")?.trim());
    const firestore = new FirestoreAdminClient();
    const now = new Date();
    const bookingDocuments = await activeInstantBookings(firestore, now);
    const presenceCache = new Map<string, PresenceRow[]>();

    let active = 0;
    let skipped = 0;
    let matchUpserts = 0;
    let matchDeletes = 0;

    for (const bookingDocument of bookingDocuments) {
      const result = await maintainBookingMatches({
        firestore,
        bookingDocument,
        url,
        serviceRoleKey,
        now,
        presenceCache,
      });

      if (result.active) {
        active += 1;
      } else {
        skipped += 1;
      }

      matchUpserts += result.upserts;
      matchDeletes += result.deletes;
    }

    return jsonResponse({
      processed: bookingDocuments.length,
      active,
      skipped,
      matchUpserts,
      matchDeletes,
      saturated: bookingDocuments.length === bookingBatchLimit,
    });
  } catch (error) {
    console.error(
      "maintain-instant-matches failed:",
      safeError(error),
    );
    return jsonResponse(
      { error: "Instant match maintenance failed." },
      500,
    );
  }
});

async function activeInstantBookings(
  firestore: FirestoreAdminClient,
  now: Date,
): Promise<FirestoreDocument[]> {
  const cutoff = new Date(now.getTime() - instantSearchLifetimeMs);

  return await firestore.runQuery({
    from: [{ collectionId: "bookings" }],
    where: {
      compositeFilter: {
        op: "AND",
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: "status" },
              op: "EQUAL",
              value: { stringValue: "searching" },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: "bookingType" },
              op: "EQUAL",
              value: { stringValue: "instant" },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: "searchingAt" },
              op: "GREATER_THAN",
              value: { timestampValue: cutoff.toISOString() },
            },
          },
        ],
      },
    },
    orderBy: [
      {
        field: { fieldPath: "searchingAt" },
        direction: "ASCENDING",
      },
    ],
    limit: bookingBatchLimit,
  });
}

async function maintainBookingMatches({
  firestore,
  bookingDocument,
  url,
  serviceRoleKey,
  now,
  presenceCache,
}: {
  firestore: FirestoreAdminClient;
  bookingDocument: FirestoreDocument;
  url: string;
  serviceRoleKey: string;
  now: Date;
  presenceCache: Map<string, PresenceRow[]>;
}): Promise<MatchMaintenanceResult> {
  const bookingId = documentId(bookingDocument);

  if (!bookingIdPattern.test(bookingId)) {
    return { active: false, upserts: 0, deletes: 0 };
  }

  const booking = decodeDocument(bookingDocument);
  const customerId = text(booking.customerId);
  const serviceId = text(booking.serviceId);
  const searchingAt = dateValue(booking.searchingAt);
  const customerLatitude = finiteNumber(booking.latitude);
  const customerLongitude = finiteNumber(booking.longitude);

  if (
    text(booking.status) !== "searching" ||
    text(booking.bookingType) !== "instant" ||
    customerId == null ||
    serviceId == null ||
    !serviceIdPattern.test(serviceId) ||
    searchingAt == null ||
    customerLatitude == null ||
    customerLongitude == null ||
    !validCoordinate(customerLatitude, customerLongitude)
  ) {
    const deleted = await expireBookingMatches(firestore, bookingId);
    return { active: false, upserts: 0, deletes: deleted };
  }

  const elapsedMs = now.getTime() - searchingAt.getTime();
  if (elapsedMs < 0 || elapsedMs >= instantSearchLifetimeMs) {
    const deleted = await expireBookingMatches(firestore, bookingId);
    return { active: false, upserts: 0, deletes: deleted };
  }

  const jobRequestDocument = await firestore.getDocument(
    `job_requests/${bookingId}`,
  );

  if (jobRequestDocument == null) {
    const deleted = await expireBookingMatches(firestore, bookingId);
    return { active: false, upserts: 0, deletes: deleted };
  }

  const jobRequest = decodeDocument(jobRequestDocument);

  if (
    text(jobRequest.bookingId) !== bookingId ||
    text(jobRequest.status) !== "searching" ||
    text(jobRequest.bookingType) !== "instant" ||
    text(jobRequest.serviceId) !== serviceId
  ) {
    const deleted = await expireBookingMatches(firestore, bookingId);
    return { active: false, upserts: 0, deletes: deleted };
  }

  const radiusKm = instantRadiusKm(elapsedMs);
  const targetWorkerId = text(jobRequest.targetWorkerId) ??
    text(booking.targetWorkerId);

  let presence = presenceCache.get(serviceId);
  if (presence == null) {
    presence = await loadFreshPresenceForService({
      url,
      serviceRoleKey,
      serviceId,
      now,
    });
    presenceCache.set(serviceId, presence);
  }

  const eligibleWorkerIds = new Set<string>();
  const coarseDistances = new Map<string, number>();

  for (const row of presence) {
    if (
      row.worker_id === customerId ||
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
  let upserts = 0;
  let deletes = 0;

  const previouslyMatched = new Set(existingMatches.map((document) =>
    text(decodeDocument(document).workerId)));
  for (const workerId of eligibleWorkerIds) {
    if (!previouslyMatched.has(workerId)) {
      const notification = await newInstantMatchNotification(
        firestore, bookingId, workerId, customerId,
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
    upserts += 1;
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
      deletes += 1;
    }
  }

  await commitInChunks(firestore, writes);

  return { active: true, upserts, deletes };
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
): Promise<number> {
  if (!bookingIdPattern.test(bookingId)) {
    return 0;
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

  return existing.length;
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

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : "Unknown server error";
}