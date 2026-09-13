import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';

export type BoundedJsonResult =
  | { kind: 'ok'; body: Record<string, unknown> }
  | { kind: 'invalid' }
  | { kind: 'too-large' };

type RateLimit = {
  bucket: 'check_phone_ip' | 'check_phone_phone' |
    'auth_bridge_ip' | 'auth_bridge_user';
  identifier: string;
  windowSeconds: number;
  requestLimit: number;
};

export async function readBoundedJsonObject(
  request: Request,
  maximumBytes: number,
  allowEmptyBody = false,
): Promise<BoundedJsonResult> {
  const contentLength = request.headers.get('content-length');
  if (contentLength != null) {
    if (!/^\d{1,10}$/.test(contentLength)) return { kind: 'invalid' };
    if (Number(contentLength) > maximumBytes) return { kind: 'too-large' };
  }

  if (request.body == null) {
    return allowEmptyBody
      ? { kind: 'ok', body: {} }
      : { kind: 'invalid' };
  }

  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let receivedBytes = 0;

  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      receivedBytes += value.byteLength;
      if (receivedBytes > maximumBytes) {
        await reader.cancel();
        return { kind: 'too-large' };
      }
      chunks.push(value);
    }
  } catch (_) {
    return { kind: 'invalid' };
  }

  if (receivedBytes === 0) {
    return allowEmptyBody
      ? { kind: 'ok', body: {} }
      : { kind: 'invalid' };
  }

  const bytes = new Uint8Array(receivedBytes);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }

  try {
    const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
    const body: unknown = JSON.parse(text);
    return body != null && typeof body === 'object' && !Array.isArray(body)
      ? { kind: 'ok', body: body as Record<string, unknown> }
      : { kind: 'invalid' };
  } catch (_) {
    return { kind: 'invalid' };
  }
}

export function clientAddress(request: Request): string | null {
  const candidates = [
    request.headers.get('cf-connecting-ip'),
    request.headers.get('x-forwarded-for')?.split(',')[0],
    request.headers.get('x-real-ip'),
  ];

  for (const candidate of candidates) {
    const address = candidate?.trim().toLowerCase();
    if (
      address != null &&
      address.length >= 3 &&
      address.length <= 64 &&
      /^[0-9a-f:.]+$/.test(address)
    ) {
      return address;
    }
  }
  return null;
}

export async function enforceRateLimits(
  admin: SupabaseClient,
  secret: string,
  limits: RateLimit[],
): Promise<boolean> {
  const outcomes = await Promise.all(limits.map(async (limit) => {
    const identifierHash = await hashIdentifier(
      secret,
      limit.bucket,
      limit.identifier,
    );
    const { data, error } = await admin.rpc(
      'servly_consume_edge_rate_limit',
      {
        target_bucket: limit.bucket,
        target_identifier_hash: identifierHash,
        target_window_seconds: limit.windowSeconds,
        target_request_limit: limit.requestLimit,
      },
    );
    if (error || typeof data !== 'boolean') {
      throw new Error('Rate-limit service is unavailable.');
    }
    return data;
  }));
  return outcomes.every((allowed) => allowed);
}

async function hashIdentifier(
  secret: string,
  bucket: string,
  identifier: string,
): Promise<string> {
  const bytes = new TextEncoder().encode(`${secret}:${bucket}:${identifier}`);
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
}
