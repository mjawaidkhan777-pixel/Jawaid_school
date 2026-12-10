// Small fetch wrapper for the school API. The JWT is kept in sessionStorage
// (cleared when the browser tab closes) and sent as a Bearer token.

const TOKEN_KEY = 'school.token';
const USER_KEY = 'school.user';

export interface SessionUser {
  id: string;
  name: string;
  role: 'admin' | 'accountant' | 'teacher' | 'parent' | 'canteen' | 'gate';
}

export class ApiError extends Error {
  constructor(public status: number, public code: string, message: string, public details?: unknown) {
    super(message);
  }
}

export const session = {
  get token() {
    return sessionStorage.getItem(TOKEN_KEY);
  },
  get user(): SessionUser | null {
    const raw = sessionStorage.getItem(USER_KEY);
    return raw ? (JSON.parse(raw) as SessionUser) : null;
  },
  set(token: string, user: SessionUser) {
    sessionStorage.setItem(TOKEN_KEY, token);
    sessionStorage.setItem(USER_KEY, JSON.stringify(user));
  },
  clear() {
    sessionStorage.removeItem(TOKEN_KEY);
    sessionStorage.removeItem(USER_KEY);
  },
};

async function request<T>(method: string, path: string, body?: unknown): Promise<T> {
  const headers: Record<string, string> = {};
  if (session.token) headers.authorization = `Bearer ${session.token}`;
  if (body !== undefined) headers['content-type'] = 'application/json';
  const res = await fetch(`/api${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  if (res.status === 401 && session.token) {
    session.clear();
    window.location.href = '/login';
  }
  const data = res.headers.get('content-type')?.includes('application/json') ? await res.json() : null;
  if (!res.ok) {
    throw new ApiError(res.status, data?.error ?? 'error', friendlyMessage(data), data?.details);
  }
  return data as T;
}

function friendlyMessage(data: { message?: string; error?: string; details?: { path?: string[]; message?: string }[] } | null): string {
  if (!data) return 'Request failed';
  if (data.error === 'validation_error' && Array.isArray(data.details) && data.details[0]) {
    const d = data.details[0];
    return `${d.path?.join('.') || 'Input'}: ${d.message}`;
  }
  if (data.error === 'conflict') return 'This record already exists (duplicate code, email or number).';
  return data.message ?? 'Request failed';
}

export const api = {
  get: <T>(path: string) => request<T>('GET', path),
  post: <T>(path: string, body?: unknown) => request<T>('POST', path, body ?? {}),
  put: <T>(path: string, body: unknown) => request<T>('PUT', path, body),
  patch: <T>(path: string, body: unknown) => request<T>('PATCH', path, body),
  del: <T>(path: string) => request<T>('DELETE', path),
  /** Loads an authenticated image (e.g. QR code PNG) as an object URL for <img src>. */
  async imageUrl(path: string): Promise<string> {
    const res = await fetch(`/api${path}`, { headers: { authorization: `Bearer ${session.token}` } });
    if (!res.ok) throw new ApiError(res.status, 'image', 'Could not load image');
    return URL.createObjectURL(await res.blob());
  },
  /** Downloads an authenticated file (e.g. a PDF) under the name the server gives it. */
  async download(path: string, fallbackName: string): Promise<void> {
    const res = await fetch(`/api${path}`, { headers: { authorization: `Bearer ${session.token}` } });
    if (!res.ok) {
      const data = res.headers.get('content-type')?.includes('application/json') ? await res.json() : null;
      throw new ApiError(res.status, data?.error ?? 'download', data?.message ?? 'Could not download the file');
    }
    const name = /filename="([^"]+)"/.exec(res.headers.get('content-disposition') ?? '')?.[1] ?? fallbackName;
    const url = URL.createObjectURL(await res.blob());
    const a = document.createElement('a');
    a.href = url;
    a.download = name;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10_000);
  },
};

/** Builds a query string, skipping empty values. */
export function qs(params: Record<string, string | undefined | null>): string {
  const p = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) if (v) p.set(k, v);
  const s = p.toString();
  return s ? `?${s}` : '';
}
