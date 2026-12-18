/**
 * Extra D1 tables, created on first use (all IF NOT EXISTS), so a deploy never
 * depends on a separate migration step. 0001_init.sql still owns the core tables.
 */
let ready: Promise<unknown> | null = null;

export function ensureSchema(db: D1Database): Promise<unknown> {
  ready ??= db
    .batch([
      db.prepare(`CREATE TABLE IF NOT EXISTS invites (
        code       TEXT PRIMARY KEY,
        server_id  TEXT NOT NULL,
        created_by TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        expires_at INTEGER,
        max_uses   INTEGER,
        uses       INTEGER NOT NULL DEFAULT 0,
        revoked    INTEGER NOT NULL DEFAULT 0
      )`),
      db.prepare("CREATE INDEX IF NOT EXISTS idx_invites_server ON invites(server_id)"),
      db.prepare(`CREATE TABLE IF NOT EXISTS dms (
        id         TEXT PRIMARY KEY,
        user_a     TEXT NOT NULL,
        user_b     TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        UNIQUE (user_a, user_b)
      )`),
      db.prepare(`CREATE TABLE IF NOT EXISTS presence (
        user_id   TEXT PRIMARY KEY,
        last_seen INTEGER NOT NULL
      )`),
      db.prepare(`CREATE TABLE IF NOT EXISTS channel_activity (
        channel_id    TEXT PRIMARY KEY,
        last_ts       INTEGER NOT NULL,
        last_user_id  TEXT NOT NULL,
        last_username TEXT NOT NULL,
        last_preview  TEXT NOT NULL
      )`),
    ])
    .catch((err: unknown) => {
      ready = null;
      throw err;
    });
  return ready;
}
