import type { ChannelInfo, GifResult, LinkPreview, Member, Role, ServerInfo, User } from "@hivvo/shared";

const TOKEN_KEY = "hivvo.token";

export class ApiError extends Error {
  constructor(
    public code: string,
    public status: number,
  ) {
    super(code);
  }
}

export function getToken(): string | null {
  try {
    return localStorage.getItem(TOKEN_KEY);
  } catch {
    return null;
  }
}

export function setToken(token: string | null) {
  try {
    if (token) localStorage.setItem(TOKEN_KEY, token);
    else localStorage.removeItem(TOKEN_KEY);
  } catch {
    // Ignore: the session just won't survive a reload.
  }
}

async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers);
  const token = getToken();
  if (token) headers.set("Authorization", `Bearer ${token}`);

  let response: Response;
  try {
    response = await fetch(path, { ...init, headers });
  } catch {
    throw new ApiError("network", 0);
  }

  const body = (await response.json().catch(() => null)) as { error?: string } | null;
  if (!response.ok) throw new ApiError(body?.error ?? "generic", response.status);
  return body as T;
}

function json(method: string, body: unknown): RequestInit {
  return { method, headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) };
}

interface AuthResult {
  token: string;
  user: User;
}

export const api = {
  register: (email: string, username: string, password: string) =>
    request<AuthResult>("/api/auth/register", json("POST", { email, username, password })),
  login: (email: string, password: string) =>
    request<AuthResult>("/api/auth/login", json("POST", { email, password })),
  logout: () => request<{ ok: true }>("/api/auth/logout", { method: "POST" }),
  me: () => request<{ user: User }>("/api/me"),

  servers: () => request<{ servers: ServerInfo[] }>("/api/servers"),
  createServer: (name: string) => request<{ server: ServerInfo }>("/api/servers", json("POST", { name })),
  joinServer: (code: string) => request<{ server: ServerInfo }>("/api/servers/join", json("POST", { code })),

  channels: (serverId: string) => request<{ channels: ChannelInfo[] }>(`/api/servers/${serverId}/channels`),
  createChannel: (serverId: string, name: string) =>
    request<{ channel: ChannelInfo }>(`/api/servers/${serverId}/channels`, json("POST", { name })),

  members: (serverId: string) => request<{ members: Member[] }>(`/api/servers/${serverId}/members`),
  setRole: (serverId: string, userId: string, role: Exclude<Role, "owner">) =>
    request<{ ok: true }>(`/api/servers/${serverId}/members/${userId}`, json("PATCH", { role })),

  kickMember: (serverId: string, userId: string) =>
    request<{ ok: true }>(`/api/servers/${serverId}/members/${userId}`, { method: "DELETE" }),

  gifs: (q: string, offset = 0) =>
    request<{ gifs: GifResult[]; next: number | null }>(
      `/api/gifs?q=${encodeURIComponent(q)}&offset=${offset}`,
    ),

  preview: (url: string) =>
    request<{ preview: LinkPreview | null }>(`/api/preview?url=${encodeURIComponent(url)}`),

  async upload(file: File): Promise<string> {
    const result = await request<{ url: string }>("/api/upload", {
      method: "POST",
      headers: { "Content-Type": file.type },
      body: file,
    });
    return result.url;
  },
};
