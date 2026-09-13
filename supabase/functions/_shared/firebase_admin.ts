import { SignJWT, importPKCS8 } from 'npm:jose@5';

export type FirestoreFields = Record<string, FirestoreValue>;

export type FirestoreValue =
  | { nullValue: null }
  | { booleanValue: boolean }
  | { integerValue: string }
  | { doubleValue: number }
  | { timestampValue: string }
  | { stringValue: string }
  | { mapValue: { fields: FirestoreFields } }
  | { arrayValue: { values?: FirestoreValue[] } };

export type FirestoreDocument = {
  name: string;
  fields?: FirestoreFields;
  createTime?: string;
  updateTime?: string;
};

type CachedToken = { value: string; expiresAt: number };
let cachedToken: CachedToken | null = null;

function requiredEnvironment(name: string): string {
  const value = Deno.env.get(name)?.trim();
  if (!value) {
    throw new Error(`Missing server configuration: ${name}`);
  }
  return value;
}

export async function firebaseAccessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken != null && cachedToken.expiresAt > now + 60) {
    return cachedToken.value;
  }

  const clientEmail = requiredEnvironment('FIREBASE_CLIENT_EMAIL');
  const privateKey = requiredEnvironment('FIREBASE_PRIVATE_KEY').replace(
    /\\n/g,
    '\n',
  );
  const signingKey = await importPKCS8(privateKey, 'RS256');
  const assertion = await new SignJWT({
    scope:
      'https://www.googleapis.com/auth/cloud-platform https://www.googleapis.com/auth/firebase.messaging',
  })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(clientEmail)
    .setSubject(clientEmail)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(signingKey);

  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const payload = await response.json();
  if (!response.ok || typeof payload?.access_token !== 'string') {
    throw new Error('Firebase server authentication failed.');
  }
  cachedToken = {
    value: payload.access_token,
    expiresAt: now + Number(payload.expires_in ?? 3600),
  };
  return cachedToken.value;
}

export class FirestoreAdminClient {
  constructor(
    readonly projectId = requiredEnvironment('FIREBASE_PROJECT_ID'),
  ) {}

  get databaseRoot(): string {
    return `projects/${this.projectId}/databases/(default)`;
  }

  documentName(path: string): string {
    return `${this.databaseRoot}/documents/${path}`;
  }

  async getDocument(path: string): Promise<FirestoreDocument | null> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.documentName(path)}`,
    );
    if (response.status === 404) {
      return null;
    }
    if (!response.ok) {
      throw new Error(`Firestore read failed (${response.status}).`);
    }
    return await response.json();
  }

  async runQuery(
    structuredQuery: Record<string, unknown>,
  ): Promise<FirestoreDocument[]> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.databaseRoot}/documents:runQuery`,
      {
        method: 'POST',
        body: JSON.stringify({ structuredQuery }),
      },
    );
    if (!response.ok) {
      throw new Error(`Firestore query failed (${response.status}).`);
    }
    const rows = await response.json();
    return Array.isArray(rows)
      ? rows
          .map((row) => row?.document)
          .filter((document): document is FirestoreDocument => document != null)
      : [];
  }

  async listDocuments(
    collectionPath: string,
    pageSize = 100,
  ): Promise<FirestoreDocument[]> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.databaseRoot}/documents/${collectionPath}?pageSize=${pageSize}`,
    );
    if (response.status === 404) {
      return [];
    }
    if (!response.ok) {
      throw new Error(`Firestore list failed (${response.status}).`);
    }
    const payload = await response.json();
    return Array.isArray(payload?.documents) ? payload.documents : [];
  }

  async commit(writes: Record<string, unknown>[]): Promise<void> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.databaseRoot}/documents:commit`,
      {
        method: 'POST',
        body: JSON.stringify({ writes }),
      },
    );
    if (!response.ok) {
      throw new Error(`Firestore commit failed (${response.status}).`);
    }
  }

  async beginTransaction(): Promise<string> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.databaseRoot}/documents:beginTransaction`,
      { method: 'POST', body: '{}' },
    );
    if (!response.ok) {
      throw new Error(`Firestore transaction start failed (${response.status}).`);
    }
    const payload = await response.json();
    if (typeof payload?.transaction !== 'string') {
      throw new Error('Firestore transaction start returned no transaction.');
    }
    return payload.transaction;
  }

  async batchGet(
    paths: string[],
    transaction: string,
  ): Promise<Map<string, FirestoreDocument | null>> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.databaseRoot}/documents:batchGet`,
      {
        method: 'POST',
        body: JSON.stringify({
          documents: paths.map((path) => this.documentName(path)),
          transaction,
        }),
      },
    );
    if (!response.ok) {
      throw new Error(`Firestore transactional read failed (${response.status}).`);
    }
    const result = new Map<string, FirestoreDocument | null>();
    for (const path of paths) result.set(path, null);
    const text = await response.text();
    const trimmed = text.trim();
    let rows: Array<{ found?: FirestoreDocument; missing?: string }> = [];
    if (trimmed) {
      try {
        const parsed = JSON.parse(trimmed);
        rows = (Array.isArray(parsed) ? parsed : [parsed]) as Array<{
          found?: FirestoreDocument;
          missing?: string;
        }>;
      } catch {
        rows = trimmed
          .split(/\r?\n/)
          .filter(Boolean)
          .map((line) => JSON.parse(line));
      }
    }
    for (const row of rows) {
      const name = row?.found?.name ?? row?.missing;
      if (typeof name !== 'string') continue;
      const path = name.split('/documents/')[1];
      if (path && result.has(path)) result.set(path, row.found ?? null);
    }
    return result;
  }

  async commitTransaction(
    transaction: string,
    writes: Record<string, unknown>[],
  ): Promise<void> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.databaseRoot}/documents:commit`,
      { method: 'POST', body: JSON.stringify({ transaction, writes }) },
    );
    if (!response.ok) {
      throw new Error(`Firestore transaction commit failed (${response.status}).`);
    }
  }

  async deleteDocument(path: string): Promise<void> {
    const response = await this.request(
      `https://firestore.googleapis.com/v1/${this.documentName(path)}`,
      { method: 'DELETE' },
    );
    if (!response.ok && response.status !== 404) {
      throw new Error(`Firestore delete failed (${response.status}).`);
    }
  }

  updateWrite(
    path: string,
    values: Record<string, unknown>,
    options: { updateTime?: string; updateMask?: string[] } = {},
  ): Record<string, unknown> {
    const updateMask = options.updateMask ?? Object.keys(values);
    return {
      update: {
        name: this.documentName(path),
        fields: encodeFields(values),
      },
      updateMask: { fieldPaths: updateMask },
      ...(options.updateTime
        ? { currentDocument: { updateTime: options.updateTime } }
        : {}),
    };
  }

  deleteWrite(path: string): Record<string, unknown> {
    return { delete: this.documentName(path) };
  }

  private async request(url: string, init: RequestInit = {}): Promise<Response> {
    const token = await firebaseAccessToken();
    return fetch(url, {
      ...init,
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
        ...init.headers,
      },
    });
  }
}

export function encodeFields(values: Record<string, unknown>): FirestoreFields {
  return Object.fromEntries(
    Object.entries(values).map(([key, value]) => [key, encodeValue(value)]),
  );
}

export function encodeValue(value: unknown): FirestoreValue {
  if (value == null) return { nullValue: null };
  if (typeof value === 'boolean') return { booleanValue: value };
  if (typeof value === 'number') {
    return Number.isInteger(value)
      ? { integerValue: String(value) }
      : { doubleValue: value };
  }
  if (value instanceof Date) return { timestampValue: value.toISOString() };
  if (typeof value === 'string') return { stringValue: value };
  if (Array.isArray(value)) {
    return { arrayValue: { values: value.map(encodeValue) } };
  }
  if (typeof value === 'object') {
    return { mapValue: { fields: encodeFields(value as Record<string, unknown>) } };
  }
  throw new Error('Unsupported Firestore value.');
}

export function decodeValue(value: FirestoreValue | undefined): unknown {
  if (value == null || 'nullValue' in value) return null;
  if ('booleanValue' in value) return value.booleanValue;
  if ('integerValue' in value) return Number(value.integerValue);
  if ('doubleValue' in value) return value.doubleValue;
  if ('timestampValue' in value) return value.timestampValue;
  if ('stringValue' in value) return value.stringValue;
  if ('arrayValue' in value) {
    return (value.arrayValue.values ?? []).map(decodeValue);
  }
  return Object.fromEntries(
    Object.entries(value.mapValue.fields ?? {}).map(([key, item]) => [
      key,
      decodeValue(item),
    ]),
  );
}

export function decodeDocument(
  document: FirestoreDocument,
): Record<string, unknown> {
  return Object.fromEntries(
    Object.entries(document.fields ?? {}).map(([key, value]) => [
      key,
      decodeValue(value),
    ]),
  );
}

export function documentId(document: FirestoreDocument): string {
  return document.name.substring(document.name.lastIndexOf('/') + 1);
}

export function verifyCronRequest(request: Request): boolean {
  const expected = Deno.env.get('SERVLY_CRON_SECRET');
  const provided = request.headers.get('x-servly-cron-secret');
  if (!expected || !provided) {
    return false;
  }

  const expectedBytes = new TextEncoder().encode(expected);
  const providedBytes = new TextEncoder().encode(provided);
  if (
    expectedBytes.length < 32 ||
    expectedBytes.length > 512 ||
    expectedBytes.length !== providedBytes.length
  ) {
    return false;
  }

  let difference = 0;
  for (let index = 0; index < expectedBytes.length; index += 1) {
    difference |= expectedBytes[index] ^ providedBytes[index];
  }
  return difference === 0;
}

export function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Cache-Control': 'no-store',
      'Content-Type': 'application/json',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}
