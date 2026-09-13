import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
} from '../_shared/firebase_admin.ts';
import {
  resolveJourneyRouteAuthorization,
} from './authorization.mjs';

const maximumRequestBodyBytes = 2048;
const minimumAccessTokenLength = 32;
const maximumAccessTokenLength = 8192;
const minimumRequestIntervalMs = 20000;
const maximumRouteDistanceMeters = 200000;
const userIdPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const requestWindows = new Map<string, number>();

type BoundedJsonResult =
  | { kind: 'ok'; body: Record<string, unknown> }
  | { kind: 'invalid' }
  | { kind: 'too-large' };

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
    const url = Deno.env.get('SUPABASE_URL');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const routeApiKey = Deno.env.get('OPENROUTESERVICE_API_KEY')?.trim();
    if (!url || !anonKey || !routeApiKey) {
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }

    const callerClient = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: userData, error: userError } =
      await callerClient.auth.getUser(accessToken);
    if (userError || !userData.user || !userIdPattern.test(userData.user.id)) {
      return jsonResponse({ error: 'Invalid session.' }, 401);
    }

    const bodyResult = await readBoundedJsonObject(
      request,
      maximumRequestBodyBytes,
    );
    if (bodyResult.kind === 'too-large') {
      return jsonResponse({ error: 'Request body is too large.' }, 413);
    }
    if (bodyResult.kind === 'invalid') {
      return jsonResponse({ error: 'Invalid request.' }, 400);
    }

    const bookingId = text(bodyResult.body.bookingId);
    const originValue = bodyResult.body.origin;
    const origin = coordinate(originValue);
    if (
      !bookingId ||
      !/^[A-Za-z0-9_-]{6,128}$/.test(bookingId) ||
      origin == null
    ) {
      return jsonResponse({ error: 'Invalid route request.' }, 400);
    }

    const firestore = new FirestoreAdminClient();
    const bookingDocument = await firestore.getDocument(`bookings/${bookingId}`);
    if (bookingDocument == null) {
      return bookingAccessDenied();
    }
    const booking = decodeDocument(bookingDocument);
    const destination = coordinate({
      latitude: booking.latitude,
      longitude: booking.longitude,
    });
    const callerId = userData.user.id;

    const routeAuthorization = resolveJourneyRouteAuthorization({
      bookingId,
      booking,
      callerId,
    });
    if (routeAuthorization == null || destination == null) {
      return bookingAccessDenied();
    }

    if (distanceMeters(origin, destination) > maximumRouteDistanceMeters) {
      return jsonResponse({ error: 'Route is outside the supported area.' }, 422);
    }

    const windowKey = `${callerId}:${bookingId}`;
    const now = Date.now();
    pruneRequestWindows(now);
    const previousRequestAt = requestWindows.get(windowKey);
    if (
      previousRequestAt != null &&
      now - previousRequestAt < minimumRequestIntervalMs
    ) {
      return jsonResponse({ error: 'Route refresh is too frequent.' }, 429);
    }
    requestWindows.set(windowKey, now);

    const abortController = new AbortController();
    const timeout = setTimeout(() => abortController.abort(), 10000);
    let providerResponse: Response;
    try {
      providerResponse = await fetch(
        'https://api.openrouteservice.org/v2/directions/driving-car/geojson',
        {
          method: 'POST',
          headers: {
            Authorization: routeApiKey,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            coordinates: [
              [origin.longitude, origin.latitude],
              [destination.longitude, destination.latitude],
            ],
            instructions: false,
          }),
          signal: abortController.signal,
        },
      );
    } finally {
      clearTimeout(timeout);
    }

    if (!providerResponse.ok) {
      throw new Error(`Route provider failed (${providerResponse.status}).`);
    }
    const providerPayload: unknown = await providerResponse.json();
    const route = parseProviderRoute(providerPayload);
    if (route == null) {
      throw new Error('Route provider returned an invalid response.');
    }

    return jsonResponse({
      points: route.points,
      distanceMeters: route.distanceMeters,
      durationSeconds: route.durationSeconds,
      generatedAt: new Date().toISOString(),
    });
  } catch (error) {
    console.error('journey-route failed:', safeError(error));
    return jsonResponse({ error: 'Road route is temporarily unavailable.' }, 502);
  }
});

function parseProviderRoute(value: unknown): {
  points: [number, number][];
  distanceMeters: number;
  durationSeconds: number;
} | null {
  if (value == null || typeof value !== 'object') return null;
  const features = (value as Record<string, unknown>).features;
  if (!Array.isArray(features) || features.length < 1) return null;
  const feature = features[0];
  if (feature == null || typeof feature !== 'object') return null;
  const featureRecord = feature as Record<string, unknown>;
  const geometry = featureRecord.geometry;
  const properties = featureRecord.properties;
  if (
    geometry == null ||
    typeof geometry !== 'object' ||
    properties == null ||
    typeof properties !== 'object'
  ) {
    return null;
  }

  const coordinates = (geometry as Record<string, unknown>).coordinates;
  const summary = (properties as Record<string, unknown>).summary;
  if (
    !Array.isArray(coordinates) ||
    coordinates.length < 2 ||
    summary == null ||
    typeof summary !== 'object'
  ) {
    return null;
  }

  const summaryRecord = summary as Record<string, unknown>;
  const distance = finiteNumber(summaryRecord.distance);
  const duration = finiteNumber(summaryRecord.duration);
  if (
    distance == null ||
    distance <= 0 ||
    distance > maximumRouteDistanceMeters * 2 ||
    duration == null ||
    duration <= 0 ||
    duration > 86400
  ) {
    return null;
  }

  const step = Math.max(1, Math.ceil(coordinates.length / 598));
  const points: [number, number][] = [];
  for (let index = 0; index < coordinates.length; index += step) {
    const rawCoordinate = coordinates[index];
    if (!Array.isArray(rawCoordinate) || rawCoordinate.length < 2) return null;
    const longitude = finiteNumber(rawCoordinate[0]);
    const latitude = finiteNumber(rawCoordinate[1]);
    if (
      latitude == null ||
      longitude == null ||
      !validCoordinate(latitude, longitude)
    ) {
      return null;
    }
    points.push([latitude, longitude]);
  }

  const lastCoordinate = coordinates[coordinates.length - 1];
  if (!Array.isArray(lastCoordinate) || lastCoordinate.length < 2) return null;
  const lastLongitude = finiteNumber(lastCoordinate[0]);
  const lastLatitude = finiteNumber(lastCoordinate[1]);
  if (
    lastLatitude == null ||
    lastLongitude == null ||
    !validCoordinate(lastLatitude, lastLongitude)
  ) {
    return null;
  }
  const lastPoint = points[points.length - 1];
  if (
    lastPoint == null ||
    lastPoint[0] !== lastLatitude ||
    lastPoint[1] !== lastLongitude
  ) {
    points.push([lastLatitude, lastLongitude]);
  }
  if (points.length < 2 || points.length > 600) return null;

  return {
    points,
    distanceMeters: distance,
    durationSeconds: duration,
  };
}

function coordinate(value: unknown): {
  latitude: number;
  longitude: number;
} | null {
  if (value == null || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  const record = value as Record<string, unknown>;
  const latitude = finiteNumber(record.latitude);
  const longitude = finiteNumber(record.longitude);
  return latitude != null &&
    longitude != null &&
    validCoordinate(latitude, longitude)
    ? { latitude, longitude }
    : null;
}

function validCoordinate(latitude: number, longitude: number): boolean {
  return latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180;
}

function finiteNumber(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

function distanceMeters(
  from: { latitude: number; longitude: number },
  to: { latitude: number; longitude: number },
): number {
  const radians = Math.PI / 180;
  const latitude1 = from.latitude * radians;
  const latitude2 = to.latitude * radians;
  const latitudeDelta = (to.latitude - from.latitude) * radians;
  const longitudeDelta = (to.longitude - from.longitude) * radians;
  const a = Math.sin(latitudeDelta / 2) ** 2 +
    Math.cos(latitude1) *
      Math.cos(latitude2) *
      Math.sin(longitudeDelta / 2) ** 2;
  const boundedA = Math.min(1, Math.max(0, a));
  return 6371008.8 *
    2 *
    Math.atan2(Math.sqrt(boundedA), Math.sqrt(1 - boundedA));
}

function pruneRequestWindows(now: number): void {
  for (const [key, timestamp] of requestWindows) {
    if (now - timestamp > 120000) requestWindows.delete(key);
  }
  if (requestWindows.size > 1000) requestWindows.clear();
}

function bookingAccessDenied(): Response {
  return jsonResponse({ error: 'Booking access denied.' }, 403);
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}

async function readBoundedJsonObject(
  request: Request,
  maximumBytes: number,
): Promise<BoundedJsonResult> {
  const contentLengthHeader = request.headers.get('content-length');
  if (contentLengthHeader != null) {
    if (!/^\d{1,10}$/.test(contentLengthHeader)) return { kind: 'invalid' };
    if (Number(contentLengthHeader) > maximumBytes) {
      await request.body?.cancel();
      return { kind: 'too-large' };
    }
  }
  if (request.body == null) return { kind: 'invalid' };

  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let byteLength = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      byteLength += value.byteLength;
      if (byteLength > maximumBytes) {
        await reader.cancel();
        return { kind: 'too-large' };
      }
      chunks.push(value);
    }
  } catch (_) {
    return { kind: 'invalid' };
  } finally {
    reader.releaseLock();
  }

  const bytes = new Uint8Array(byteLength);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  try {
    const value: unknown = JSON.parse(
      new TextDecoder('utf-8', { fatal: true }).decode(bytes),
    );
    if (value == null || typeof value !== 'object' || Array.isArray(value)) {
      return { kind: 'invalid' };
    }
    return { kind: 'ok', body: value as Record<string, unknown> };
  } catch (_) {
    return { kind: 'invalid' };
  }
}