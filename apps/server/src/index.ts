import { Hono } from "hono";
import { createMiddleware } from "hono/factory";
import { LIMITS, USERNAME_PATTERN, type GifResult, type Role } from "@hivvo/shared";
import {
  SESSION_TTL_MS,
  bearerToken,
  hashPassword,
  randomHex,
  sha256Hex,
  verifyPassword,
} from "./auth";

import { buildPreview, parsePublicUrl } from "./preview";
import { ensureSchema } from "./schema";

export { ChannelRoom } from "./channel-room";

interface AuthUser {
  id: string;
  username: string;
}

/** Worker secrets are not part of wrangler.jsonc, so they are declared here. */
type AppBindings = Env & { GIPHY_API_KEY?: string };

type AppEnv = { Bindings: AppBindings; Variables: { user: AuthUser } };

const app = new Hono<AppEnv>();

// ---- helpers -------------------------------------------------------------

async function readJson<T>(request: Request): Promise<Partial<T> | null> {
  try {
    const body = await request.json();
    return body && typeof body === "object" ? (body as Partial<T>) : null;
  } catch {
    return null;
  }
}

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const CHANNEL_NAME_PATTERN = /^[\p{L}\p{N}_-]{1,40}$/u;

function normalizeChannelName(raw: string): string {
  return raw.trim().toLowerCase().replace(/\s+/g, "-");
}

async function createSession(db: D1Database, userId: string): Promise<string> {
  const token = randomHex(32);
  const now = Date.now();
  await db
    .prepare("INSERT INTO sessions (token_hash, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)")
    .bind(await sha256Hex(token), userId, now, now + SESSION_TTL_MS)
    .run();
  return token;
}

async function userFromToken(db: D1Database, token: string): Promise<AuthUser | null> {
  return db
    .prepare(
      `SELECT u.id AS id, u.username AS username
         FROM sessions s JOIN users u ON u.id = s.user_id
        WHERE s.token_hash = ? AND s.expires_at > ?`,
    )
    .bind(await sha256Hex(token), Date.now())
    .first<AuthUser>();
}

async function roleIn(db: D1Database, serverId: string, userId: string): Promise<Role | null> {
  const row = await db
    .prepare("SELECT role FROM members WHERE server_id = ? AND user_id = ?")
    .bind(serverId, userId)
    .first<{ role: Role }>();
  return row?.role ?? null;
}

app.use("/api/*", async (_c, next) => {
  await ensureSchema(_c.env.DB);
  await next();
});

// "Last seen": written at most once per 30 s per user, never by the background notifier.
const seenWrites = new Map<string, number>();

function touchPresence(db: D1Database, ctx: { waitUntil(promise: Promise<unknown>): void }, userId: string) {
  const now = Date.now();
  if ((seenWrites.get(userId) ?? 0) > now - 30_000) return;
  seenWrites.set(userId, now);
  if (seenWrites.size > 5000) seenWrites.clear();
  ctx.waitUntil(
    db
      .prepare(
        "INSERT INTO presence (user_id, last_seen) VALUES (?, ?) ON CONFLICT(user_id) DO UPDATE SET last_seen = excluded.last_seen",
      )
      .bind(userId, now)
      .run()
      .then(() => undefined)
      .catch(() => undefined),
  );
}

const requireAuth = createMiddleware<AppEnv>(async (c, next) => {
  const token = bearerToken(c.req.header("authorization"));
  const user = token ? await userFromToken(c.env.DB, token) : null;
  if (!user) return c.json({ error: "unauthorized" }, 401);
  c.set("user", user);
  if (c.req.header("x-hivvo-background") !== "1") touchPresence(c.env.DB, c.executionCtx, user.id);
  await next();
});

// ---- link previews ---------------------------------------------------------

// Best-effort per-isolate limiter: 30 previews per user per minute.
const previewHits = new Map<string, { count: number; resetAt: number }>();

app.get("/api/preview", requireAuth, async (c) => {
  const raw = (c.req.query("url") ?? "").trim();
  // Local testing only: wrangler dev --var PREVIEW_ALLOW_PRIVATE:1 lets previews hit localhost.
  const allowPrivate = (c.env as unknown as Record<string, unknown>).PREVIEW_ALLOW_PRIVATE === "1";
  if (raw.length > 2000 || !parsePublicUrl(raw, allowPrivate)) return c.json({ error: "invalid_url" }, 400);

  const userId = c.get("user").id;
  const now = Date.now();
  const hit = previewHits.get(userId);
  if (!hit || hit.resetAt < now) {
    previewHits.set(userId, { count: 1, resetAt: now + 60_000 });
  } else if (++hit.count > 30) {
    return c.json({ error: "rate_limited" }, 429);
  }
  if (previewHits.size > 5000) previewHits.clear();

  // Cache for an hour so a popular link is fetched once, not once per viewer.
  const cache = caches.default;
  const cacheKey = new Request(`https://hivvo-preview.invalid/?v=4&u=${encodeURIComponent(raw)}`);
  const cached = await cache.match(cacheKey);
  if (cached) return new Response(cached.body, cached);

  const preview = await buildPreview(raw, { allowPrivate });
  const response = c.json({ preview });
  const stored = new Response(JSON.stringify({ preview }), {
    headers: { "content-type": "application/json", "cache-control": `public, max-age=${preview ? 3600 : 300}` },
  });
  c.executionCtx.waitUntil(cache.put(cacheKey, stored));
  return response;
});

// ---- auth ----------------------------------------------------------------

app.post("/api/auth/register", async (c) => {
  const body = await readJson<{ email: string; username: string; password: string }>(c.req.raw);
  const email = typeof body?.email === "string" ? body.email.trim().toLowerCase() : "";
  const username = typeof body?.username === "string" ? body.username.trim() : "";
  const password = typeof body?.password === "string" ? body.password : "";

  if (!EMAIL_PATTERN.test(email) || email.length > 254) return c.json({ error: "invalid_email" }, 400);
  if (!USERNAME_PATTERN.test(username)) return c.json({ error: "invalid_username" }, 400);
  if (password.length < LIMITS.passwordMin || password.length > 200) {
    return c.json({ error: "invalid_password" }, 400);
  }

  const taken = await c.env.DB.prepare(
    "SELECT email, username FROM users WHERE email = ? OR username = ? COLLATE NOCASE",
  )
    .bind(email, username)
    .first<{ email: string; username: string }>();
  if (taken) {
    return c.json({ error: taken.email === email ? "email_taken" : "username_taken" }, 409);
  }

  const id = crypto.randomUUID();
  const { hash, salt } = await hashPassword(password);
  await c.env.DB.prepare(
    "INSERT INTO users (id, email, username, password_hash, password_salt, created_at) VALUES (?, ?, ?, ?, ?, ?)",
  )
    .bind(id, email, username, hash, salt, Date.now())
    .run();

  const token = await createSession(c.env.DB, id);
  return c.json({ token, user: { id, username } }, 201);
});

app.post("/api/auth/login", async (c) => {
  const body = await readJson<{ email: string; password: string }>(c.req.raw);
  const email = typeof body?.email === "string" ? body.email.trim().toLowerCase() : "";
  const password = typeof body?.password === "string" ? body.password : "";

  const row = await c.env.DB.prepare(
    "SELECT id, username, password_hash, password_salt FROM users WHERE email = ?",
  )
    .bind(email)
    .first<{ id: string; username: string; password_hash: string; password_salt: string }>();

  // Hash even when the account is missing so response time doesn't reveal it.
  const salt = row?.password_salt ?? "00".repeat(16);
  const expected = row?.password_hash ?? "00".repeat(32);
  const ok = await verifyPassword(password, salt, expected);
  if (!row || !ok) return c.json({ error: "invalid_credentials" }, 401);

  const token = await createSession(c.env.DB, row.id);
  return c.json({ token, user: { id: row.id, username: row.username } });
});

app.post("/api/auth/logout", requireAuth, async (c) => {
  const token = bearerToken(c.req.header("authorization"));
  if (token) {
    await c.env.DB.prepare("DELETE FROM sessions WHERE token_hash = ?")
      .bind(await sha256Hex(token))
      .run();
  }
  return c.json({ ok: true });
});

app.get("/api/me", requireAuth, (c) => c.json({ user: c.get("user") }));

app.patch("/api/me", requireAuth, async (c) => {
  const body = await readJson<{ username: string }>(c.req.raw);
  const username = typeof body?.username === "string" ? body.username.trim() : "";
  if (!USERNAME_PATTERN.test(username)) return c.json({ error: "invalid_username" }, 400);

  const me = c.get("user");
  const taken = await c.env.DB.prepare("SELECT id FROM users WHERE username = ? COLLATE NOCASE AND id != ?")
    .bind(username, me.id)
    .first();
  if (taken) return c.json({ error: "username_taken" }, 409);

  await c.env.DB.prepare("UPDATE users SET username = ? WHERE id = ?").bind(username, me.id).run();
  return c.json({ user: { id: me.id, username } });
});

// ---- servers (communities) -----------------------------------------------

app.get("/api/servers", requireAuth, async (c) => {
  const { results } = await c.env.DB.prepare(
    `SELECT s.id AS id, s.name AS name, s.invite_code AS inviteCode, m.role AS role
       FROM members m JOIN servers s ON s.id = m.server_id
      WHERE m.user_id = ? ORDER BY s.created_at`,
  )
    .bind(c.get("user").id)
    .all();
  return c.json({ servers: results });
});

app.post("/api/servers", requireAuth, async (c) => {
  const body = await readJson<{ name: string }>(c.req.raw);
  const name = typeof body?.name === "string" ? body.name.trim() : "";
  if (!name || name.length > LIMITS.nameMax) return c.json({ error: "invalid_name" }, 400);

  const user = c.get("user");
  const serverId = crypto.randomUUID();
  const channelId = crypto.randomUUID();
  const inviteCode = randomHex(4);
  const now = Date.now();

  await c.env.DB.batch([
    c.env.DB.prepare(
      "INSERT INTO servers (id, name, invite_code, owner_id, created_at) VALUES (?, ?, ?, ?, ?)",
    ).bind(serverId, name, inviteCode, user.id, now),
    c.env.DB.prepare(
      "INSERT INTO members (server_id, user_id, role, joined_at) VALUES (?, ?, 'owner', ?)",
    ).bind(serverId, user.id, now),
    c.env.DB.prepare(
      "INSERT INTO channels (id, server_id, name, created_at) VALUES (?, ?, 'general', ?)",
    ).bind(channelId, serverId, now),
  ]);

  return c.json({ server: { id: serverId, name, inviteCode, role: "owner" } }, 201);
});

app.post("/api/servers/join", requireAuth, async (c) => {
  const body = await readJson<{ code: string }>(c.req.raw);
  const code = typeof body?.code === "string" ? body.code.trim().toLowerCase() : "";
  if (!/^[0-9a-f]{8}$/.test(code)) return c.json({ error: "invalid_code" }, 400);

  const userId = c.get("user").id;
  const invite = await c.env.DB.prepare(
    "SELECT server_id, expires_at, max_uses, uses, revoked FROM invites WHERE code = ?",
  )
    .bind(code)
    .first<{ server_id: string; expires_at: number | null; max_uses: number | null; uses: number; revoked: number }>();

  const server = invite
    ? await c.env.DB.prepare("SELECT id, name, invite_code FROM servers WHERE id = ?")
        .bind(invite.server_id)
        .first<{ id: string; name: string; invite_code: string }>()
    : await c.env.DB.prepare("SELECT id, name, invite_code FROM servers WHERE invite_code = ?")
        .bind(code)
        .first<{ id: string; name: string; invite_code: string }>();
  if (!server) return c.json({ error: "invite_not_found" }, 404);

  const already = await roleIn(c.env.DB, server.id, userId);
  if (!already && invite) {
    const dead =
      invite.revoked === 1 ||
      (invite.expires_at !== null && invite.expires_at < Date.now()) ||
      (invite.max_uses !== null && invite.uses >= invite.max_uses);
    if (dead) return c.json({ error: "invite_expired" }, 410);
  }

  if (!already) {
    const result = await c.env.DB.prepare(
      "INSERT OR IGNORE INTO members (server_id, user_id, role, joined_at) VALUES (?, ?, 'member', ?)",
    )
      .bind(server.id, userId, Date.now())
      .run();
    if (invite && result.meta.changes > 0) {
      await c.env.DB.prepare("UPDATE invites SET uses = uses + 1 WHERE code = ?").bind(code).run();
    }
  }

  const role = (await roleIn(c.env.DB, server.id, userId)) ?? "member";
  return c.json({ server: { id: server.id, name: server.name, inviteCode: server.invite_code, role } });
});

// Invite links with an optional expiry and use limit (owner / moderator).
app.post("/api/servers/:id/invites", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const me = c.get("user");
  const role = await roleIn(c.env.DB, serverId, me.id);
  if (role !== "owner" && role !== "moderator") return c.json({ error: "forbidden" }, 403);

  const body = await readJson<{ hours: number | null; maxUses: number | null }>(c.req.raw);
  const hours = typeof body?.hours === "number" ? Math.floor(body.hours) : null;
  const maxUses = typeof body?.maxUses === "number" ? Math.floor(body.maxUses) : null;
  if (hours !== null && (hours < 1 || hours > 24 * 30)) return c.json({ error: "invalid_invite" }, 400);
  if (maxUses !== null && (maxUses < 1 || maxUses > 500)) return c.json({ error: "invalid_invite" }, 400);

  const code = randomHex(4);
  const now = Date.now();
  const expiresAt = hours === null ? null : now + hours * 3_600_000;
  await c.env.DB.prepare(
    "INSERT INTO invites (code, server_id, created_by, created_at, expires_at, max_uses) VALUES (?, ?, ?, ?, ?, ?)",
  )
    .bind(code, serverId, me.id, now, expiresAt, maxUses)
    .run();
  return c.json({ invite: { code, createdAt: now, expiresAt, maxUses, uses: 0 } }, 201);
});

app.get("/api/servers/:id/invites", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const role = await roleIn(c.env.DB, serverId, c.get("user").id);
  if (role !== "owner" && role !== "moderator") return c.json({ error: "forbidden" }, 403);

  const { results } = await c.env.DB.prepare(
    `SELECT code, created_at AS createdAt, expires_at AS expiresAt, max_uses AS maxUses, uses
       FROM invites
      WHERE server_id = ? AND revoked = 0
        AND (expires_at IS NULL OR expires_at > ?)
        AND (max_uses IS NULL OR uses < max_uses)
      ORDER BY created_at DESC LIMIT 50`,
  )
    .bind(serverId, Date.now())
    .all();
  return c.json({ invites: results });
});

app.delete("/api/servers/:id/invites/:code", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const role = await roleIn(c.env.DB, serverId, c.get("user").id);
  if (role !== "owner" && role !== "moderator") return c.json({ error: "forbidden" }, 403);
  await c.env.DB.prepare("UPDATE invites SET revoked = 1 WHERE code = ? AND server_id = ?")
    .bind(c.req.param("code").toLowerCase(), serverId)
    .run();
  return c.json({ ok: true });
});

/** Replaces the community's permanent invite code (the old one stops working). */
app.post("/api/servers/:id/invite-code/reset", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  if ((await roleIn(c.env.DB, serverId, c.get("user").id)) !== "owner") return c.json({ error: "forbidden" }, 403);
  const inviteCode = randomHex(4);
  await c.env.DB.prepare("UPDATE servers SET invite_code = ? WHERE id = ?").bind(inviteCode, serverId).run();
  return c.json({ inviteCode });
});

app.get("/api/servers/:id/channels", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const userId = c.get("user").id;
  if (!(await roleIn(c.env.DB, serverId, userId))) return c.json({ error: "forbidden" }, 403);

  const { results } = await c.env.DB.prepare(
    "SELECT id, server_id AS serverId, name FROM channels WHERE server_id = ? ORDER BY created_at",
  )
    .bind(serverId)
    .all<{ id: string; serverId: string; name: string }>();

  // Optional `reads=<channelId>:<timestamp>,...` gives the last-read time per channel,
  // so each channel can report its last message and how many are unread.
  const reads = new Map<string, number>();
  for (const part of (c.req.query("reads") ?? "").split(",")) {
    const [id, ts] = part.split(":");
    const n = Number(ts);
    if (id && Number.isFinite(n)) reads.set(id, n);
  }

  const channels = await Promise.all(
    results.map(async (channel) => {
      try {
        const since = reads.get(channel.id) ?? Number.MAX_SAFE_INTEGER;
        const summary = await c.env.CHANNEL.getByName(channel.id).summary(since, userId);
        return { ...channel, last: summary.last, unread: summary.unread };
      } catch (err) {
        console.error(JSON.stringify({ level: "error", message: String(err), channel: channel.id }));
        return { ...channel, last: null, unread: 0 };
      }
    }),
  );
  return c.json({ channels });
});

app.post("/api/servers/:id/channels", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const role = await roleIn(c.env.DB, serverId, c.get("user").id);
  if (role !== "owner" && role !== "moderator") return c.json({ error: "forbidden" }, 403);

  const body = await readJson<{ name: string }>(c.req.raw);
  const name = normalizeChannelName(typeof body?.name === "string" ? body.name : "");
  if (!CHANNEL_NAME_PATTERN.test(name)) return c.json({ error: "invalid_name" }, 400);

  const id = crypto.randomUUID();
  await c.env.DB.prepare("INSERT INTO channels (id, server_id, name, created_at) VALUES (?, ?, ?, ?)")
    .bind(id, serverId, name, Date.now())
    .run();
  return c.json({ channel: { id, serverId, name } }, 201);
});

app.get("/api/servers/:id/members", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  if (!(await roleIn(c.env.DB, serverId, c.get("user").id))) return c.json({ error: "forbidden" }, 403);

  const { results } = await c.env.DB.prepare(
    `SELECT u.id AS userId, u.username AS username, m.role AS role, m.joined_at AS joinedAt,
            p.last_seen AS lastSeen
       FROM members m JOIN users u ON u.id = m.user_id
       LEFT JOIN presence p ON p.user_id = u.id
      WHERE m.server_id = ?
      ORDER BY CASE m.role WHEN 'owner' THEN 0 WHEN 'moderator' THEN 1 ELSE 2 END, u.username`,
  )
    .bind(serverId)
    .all();
  return c.json({ members: results });
});

app.patch("/api/servers/:id/members/:userId", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const targetId = c.req.param("userId");
  if ((await roleIn(c.env.DB, serverId, c.get("user").id)) !== "owner") {
    return c.json({ error: "forbidden" }, 403);
  }

  const body = await readJson<{ role: Role }>(c.req.raw);
  if (body?.role !== "moderator" && body?.role !== "member") return c.json({ error: "invalid_role" }, 400);

  const targetRole = await roleIn(c.env.DB, serverId, targetId);
  if (!targetRole) return c.json({ error: "not_found" }, 404);
  if (targetRole === "owner") return c.json({ error: "cannot_change_owner" }, 400);

  await c.env.DB.prepare("UPDATE members SET role = ? WHERE server_id = ? AND user_id = ?")
    .bind(body.role, serverId, targetId)
    .run();
  return c.json({ ok: true });
});

app.delete("/api/servers/:id/members/:userId", requireAuth, async (c) => {
  const serverId = c.req.param("id");
  const targetId = c.req.param("userId");
  const me = c.get("user");

  const myRole = await roleIn(c.env.DB, serverId, me.id);
  if (myRole !== "owner" && myRole !== "moderator") return c.json({ error: "forbidden" }, 403);
  if (targetId === me.id) return c.json({ error: "cannot_kick_self" }, 400);

  const targetRole = await roleIn(c.env.DB, serverId, targetId);
  if (!targetRole) return c.json({ error: "not_found" }, 404);
  if (targetRole === "owner") return c.json({ error: "cannot_kick_owner" }, 400);
  // Moderators can only remove regular members.
  if (myRole === "moderator" && targetRole !== "member") return c.json({ error: "forbidden" }, 403);

  await c.env.DB.prepare("DELETE FROM members WHERE server_id = ? AND user_id = ?").bind(serverId, targetId).run();

  // Drop their open sockets right away; reconnecting fails because they are no longer a member.
  const { results } = await c.env.DB.prepare("SELECT id FROM channels WHERE server_id = ?")
    .bind(serverId)
    .all<{ id: string }>();
  c.executionCtx.waitUntil(
    Promise.all(
      results.map((channel) => c.env.CHANNEL.getByName(channel.id).kickUser(targetId).catch((e: unknown) => console.error("kickUser failed", e))),
    ),
  );
  return c.json({ ok: true });
});

// ---- GIFs (Giphy proxy; the API key stays a Worker secret) ------------------

app.get("/api/gifs", requireAuth, async (c) => {
  const key = c.env.GIPHY_API_KEY;
  if (!key) return c.json({ error: "gifs_unavailable" }, 503);

  const q = (c.req.query("q") ?? "").trim().slice(0, 60);
  const offset = Math.min(Math.max(Number.parseInt(c.req.query("offset") ?? "0", 10) || 0, 0), 450);
  const limit = 24;
  const params = new URLSearchParams({
    api_key: key,
    limit: String(limit),
    offset: String(offset),
    rating: "pg",
    bundle: "messaging_non_clips",
  });
  if (q) params.set("q", q);
  const endpoint = q ? "search" : "trending";

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 6000);
  let data: { data?: Array<Record<string, any>>; pagination?: { total_count?: number } };
  try {
    const response = await fetch(`https://api.giphy.com/v1/gifs/${endpoint}?${params}`, { signal: controller.signal });
    if (!response.ok) return c.json({ error: "gifs_failed" }, 502);
    data = await response.json();
  } catch {
    return c.json({ error: "gifs_failed" }, 502);
  } finally {
    clearTimeout(timer);
  }

  const gifs: GifResult[] = [];
  for (const item of data.data ?? []) {
    const img = item.images?.fixed_height;
    const still = item.images?.fixed_height_still ?? item.images?.fixed_height_small_still;
    if (typeof img?.url !== "string" || typeof still?.url !== "string") continue;
    // Strip tracking query strings; only Giphy media hosts are accepted.
    const url = img.url.split("?")[0] as string;
    const stillUrl = still.url.split("?")[0] as string;
    if (!/^https:\/\/media\d*\.giphy\.com\//.test(url) || !/^https:\/\/media\d*\.giphy\.com\//.test(stillUrl)) continue;
    gifs.push({
      id: String(item.id),
      title: String(item.title ?? "").slice(0, 100),
      url,
      still: stillUrl,
      width: Number(img.width) || 200,
      height: Number(img.height) || 200,
    });
  }
  const total = data.pagination?.total_count ?? 0;
  return c.json({ gifs, next: offset + limit < total ? offset + limit : null });
});

// ---- images (R2) ---------------------------------------------------------

const IMAGE_TYPES: Record<string, { ext: string; magic: number[][] }> = {
  "image/png": { ext: "png", magic: [[0x89, 0x50, 0x4e, 0x47]] },
  "image/jpeg": { ext: "jpg", magic: [[0xff, 0xd8, 0xff]] },
  "image/gif": { ext: "gif", magic: [[0x47, 0x49, 0x46, 0x38]] },
  "image/webp": { ext: "webp", magic: [[0x52, 0x49, 0x46, 0x46]] },
};

const CONTENT_TYPE_BY_EXT: Record<string, string> = {
  png: "image/png",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  gif: "image/gif",
  webp: "image/webp",
};

/** R2 is optional: the UPLOADS binding only exists once R2 is enabled on the account. */
function uploadsBucket(env: Env): R2Bucket | undefined {
  return (env as { UPLOADS?: R2Bucket }).UPLOADS;
}

app.post("/api/upload", requireAuth, async (c) => {
  const bucket = uploadsBucket(c.env);
  if (!bucket) return c.json({ error: "uploads_unavailable" }, 503);

  const type = (c.req.header("content-type") ?? "").split(";")[0]?.trim().toLowerCase() ?? "";
  const spec = IMAGE_TYPES[type];
  if (!spec) return c.json({ error: "unsupported_type" }, 415);

  const declared = Number(c.req.header("content-length") ?? "0");
  if (!declared || declared > LIMITS.uploadBytes) return c.json({ error: "file_too_large" }, 413);

  const bytes = new Uint8Array(await c.req.arrayBuffer());
  if (bytes.byteLength === 0 || bytes.byteLength > LIMITS.uploadBytes) {
    return c.json({ error: "file_too_large" }, 413);
  }
  if (!spec.magic.some((sig) => sig.every((byte, i) => bytes[i] === byte))) {
    return c.json({ error: "corrupt_image" }, 400);
  }

  const key = `${crypto.randomUUID()}.${spec.ext}`;
  await bucket.put(key, bytes, { httpMetadata: { contentType: type } });
  return c.json({ url: `/api/files/${key}` }, 201);
});

// Images are public by unguessable URL because <img> tags cannot send auth headers.
app.get("/api/files/:key", async (c) => {
  const key = c.req.param("key");
  const ext = /^[A-Za-z0-9-]+\.(png|jpe?g|gif|webp)$/.exec(key)?.[1];
  if (!ext) return c.json({ error: "not_found" }, 404);

  const object = await uploadsBucket(c.env)?.get(key);
  if (!object) return c.json({ error: "not_found" }, 404);

  return new Response(object.body, {
    headers: {
      "Content-Type": CONTENT_TYPE_BY_EXT[ext] ?? "application/octet-stream",
      "Cache-Control": "public, max-age=31536000, immutable",
      "X-Content-Type-Options": "nosniff",
    },
  });
});

// ---- realtime ------------------------------------------------------------

/** Role of [userId] in a channel or DM; null when the channel does not exist or access is denied. */
async function channelAccess(
  db: D1Database,
  channelId: string,
  userId: string,
): Promise<{ exists: boolean; role: Role | null }> {
  const channel = await db
    .prepare("SELECT server_id FROM channels WHERE id = ?")
    .bind(channelId)
    .first<{ server_id: string }>();
  if (channel) return { exists: true, role: await roleIn(db, channel.server_id, userId) };

  const dm = await db
    .prepare("SELECT user_a, user_b FROM dms WHERE id = ?")
    .bind(channelId)
    .first<{ user_a: string; user_b: string }>();
  if (!dm) return { exists: false, role: null };
  return { exists: true, role: dm.user_a === userId || dm.user_b === userId ? "member" : null };
}

app.get("/api/channels/:id/ws", async (c) => {
  if (c.req.header("upgrade") !== "websocket") return c.json({ error: "expected_websocket" }, 426);

  // Browsers cannot set headers on WebSocket connections, so the token rides in the query string.
  const token = c.req.query("token") ?? "";
  const user = /^[A-Za-z0-9]+$/.test(token) ? await userFromToken(c.env.DB, token) : null;
  if (!user) return c.json({ error: "unauthorized" }, 401);

  const channelId = c.req.param("id");
  const access = await channelAccess(c.env.DB, channelId, user.id);
  if (!access.exists) return c.json({ error: "not_found" }, 404);
  if (!access.role) return c.json({ error: "forbidden" }, 403);
  touchPresence(c.env.DB, c.executionCtx, user.id);

  const headers = new Headers(c.req.raw.headers);
  headers.set("x-hivvo-user-id", user.id);
  headers.set("x-hivvo-username", user.username);
  headers.set("x-hivvo-role", access.role);
  headers.set("x-hivvo-channel", channelId);

  return c.env.CHANNEL.getByName(channelId).fetch(new Request(c.req.raw, { headers }));
});

app.get("/api/channels/:id/search", requireAuth, async (c) => {
  const channelId = c.req.param("id");
  const access = await channelAccess(c.env.DB, channelId, c.get("user").id);
  if (!access.exists) return c.json({ error: "not_found" }, 404);
  if (!access.role) return c.json({ error: "forbidden" }, 403);

  const messages = await c.env.CHANNEL.getByName(channelId).search(c.req.query("q") ?? "");
  return c.json({ messages });
});

// ---- direct messages --------------------------------------------------------

function parseReads(raw: string | undefined): Map<string, number> {
  const reads = new Map<string, number>();
  for (const part of (raw ?? "").split(",")) {
    const [id, ts] = part.split(":");
    const n = Number(ts);
    if (id && Number.isFinite(n)) reads.set(id, n);
  }
  return reads;
}

app.post("/api/dms", requireAuth, async (c) => {
  const me = c.get("user");
  const body = await readJson<{ userId: string }>(c.req.raw);
  const otherId = typeof body?.userId === "string" ? body.userId : "";
  if (!otherId || otherId === me.id) return c.json({ error: "invalid_user" }, 400);

  const other = await c.env.DB.prepare("SELECT id, username FROM users WHERE id = ?")
    .bind(otherId)
    .first<{ id: string; username: string }>();
  if (!other) return c.json({ error: "not_found" }, 404);

  const shared = await c.env.DB.prepare(
    `SELECT 1 AS ok FROM members a JOIN members b ON a.server_id = b.server_id
      WHERE a.user_id = ? AND b.user_id = ? LIMIT 1`,
  )
    .bind(me.id, otherId)
    .first();
  if (!shared) return c.json({ error: "forbidden" }, 403);

  const [a, b] = me.id < otherId ? [me.id, otherId] : [otherId, me.id];
  let row = await c.env.DB.prepare("SELECT id FROM dms WHERE user_a = ? AND user_b = ?")
    .bind(a, b)
    .first<{ id: string }>();
  if (!row) {
    const id = crypto.randomUUID();
    await c.env.DB.prepare("INSERT OR IGNORE INTO dms (id, user_a, user_b, created_at) VALUES (?, ?, ?, ?)")
      .bind(id, a, b, Date.now())
      .run();
    row = await c.env.DB.prepare("SELECT id FROM dms WHERE user_a = ? AND user_b = ?")
      .bind(a, b)
      .first<{ id: string }>();
  }
  return c.json({ dm: { id: row?.id, userId: other.id, username: other.username } });
});

app.get("/api/dms", requireAuth, async (c) => {
  const me = c.get("user");
  const { results } = await c.env.DB.prepare(
    `SELECT d.id AS id, u.id AS userId, u.username AS username
       FROM dms d JOIN users u ON u.id = CASE WHEN d.user_a = ? THEN d.user_b ELSE d.user_a END
      WHERE d.user_a = ? OR d.user_b = ?
      ORDER BY d.created_at`,
  )
    .bind(me.id, me.id, me.id)
    .all<{ id: string; userId: string; username: string }>();

  const reads = parseReads(c.req.query("reads"));
  const dms = await Promise.all(
    results.map(async (dm) => {
      try {
        const since = reads.get(dm.id) ?? Number.MAX_SAFE_INTEGER;
        const summary = await c.env.CHANNEL.getByName(dm.id).summary(since, me.id);
        return { ...dm, last: summary.last, unread: summary.unread };
      } catch (err) {
        console.error(JSON.stringify({ level: "error", message: String(err), dm: dm.id }));
        return { ...dm, last: null, unread: 0 };
      }
    }),
  );
  return c.json({ dms });
});

// ---- notification inbox (read by the Android background notifier) ------------

app.get("/api/inbox", requireAuth, async (c) => {
  const me = c.get("user");
  const now = Date.now();
  const after = Math.max(Number(c.req.query("after") ?? "0") || 0, 0);
  if (after === 0) return c.json({ now, items: [] });

  const channels = await c.env.DB.prepare(
    `SELECT a.channel_id AS id, c.name AS name, s.name AS serverName, a.last_username AS username,
            a.last_preview AS preview, a.last_ts AS ts
       FROM channel_activity a
       JOIN channels c ON c.id = a.channel_id
       JOIN servers s ON s.id = c.server_id
       JOIN members m ON m.server_id = c.server_id AND m.user_id = ?
      WHERE a.last_ts > ? AND a.last_user_id != ?
      LIMIT 30`,
  )
    .bind(me.id, after, me.id)
    .all<{ id: string; name: string; serverName: string; username: string; preview: string; ts: number }>();

  const dms = await c.env.DB.prepare(
    `SELECT a.channel_id AS id, a.last_username AS username, a.last_preview AS preview, a.last_ts AS ts
       FROM channel_activity a JOIN dms d ON d.id = a.channel_id
      WHERE (d.user_a = ? OR d.user_b = ?) AND a.last_ts > ? AND a.last_user_id != ?
      LIMIT 30`,
  )
    .bind(me.id, me.id, after, me.id)
    .all<{ id: string; username: string; preview: string; ts: number }>();

  const tag = `@${me.username.toLowerCase()}`;
  const items = [
    ...channels.results.map((r) => ({
      id: r.id,
      dm: false,
      title: `${r.serverName} · #${r.name}`,
      username: r.username,
      preview: r.preview,
      mention: r.preview.toLowerCase().includes(tag),
      ts: r.ts,
    })),
    ...dms.results.map((r) => ({
      id: r.id,
      dm: true,
      title: r.username,
      username: r.username,
      preview: r.preview,
      mention: false,
      ts: r.ts,
    })),
  ];
  return c.json({ now, items });
});

// ---- fallbacks -----------------------------------------------------------

app.notFound((c) => c.json({ error: "not_found" }, 404));

app.onError((err, c) => {
  console.error(JSON.stringify({ level: "error", message: err.message, path: c.req.path }));
  return c.json({ error: "internal_error" }, 500);
});

export default app;
