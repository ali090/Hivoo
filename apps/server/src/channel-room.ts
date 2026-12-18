import { DurableObject } from "cloudflare:workers";
import { ensureSchema } from "./schema";
import {
  IMAGE_URL_PATTERN,
  LIMITS,
  REACTION_EMOJIS,
  extractMentions,
  type ChatMessage,
  type ClientEvent,
  type Poll,
  type ReadMark,
  type ReplyRef,
  type Role,
  type ServerEvent,
} from "@hivvo/shared";

interface Attachment {
  channelId?: string;
  userId: string;
  username: string;
  role: Role;
}

interface MessageRow extends Record<string, SqlStorageValue> {
  id: string;
  user_id: string;
  username: string;
  content: string;
  image_url: string | null;
  created_at: number;
  edited_at: number | null;
  reply_to: string | null;
  pinned_at: number | null;
  poll: string | null;
}

interface ReactionRow extends Record<string, SqlStorageValue> {
  message_id: string;
  emoji: string;
  user_id: string;
}

const MAX_FRAME_CHARS = 20_000;

/**
 * One Durable Object per channel. It owns the channel's message history
 * (SQLite) and every open WebSocket for that channel. Sockets use the
 * Hibernation API, so an idle channel costs nothing while connections stay open.
 */
export class ChannelRoom extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.blockConcurrencyWhile(async () => {
      const sql = this.ctx.storage.sql;
      sql.exec(`CREATE TABLE IF NOT EXISTS messages (
        id         TEXT PRIMARY KEY,
        user_id    TEXT NOT NULL,
        username   TEXT NOT NULL,
        content    TEXT NOT NULL,
        image_url  TEXT,
        created_at INTEGER NOT NULL,
        edited_at  INTEGER
      )`);
      sql.exec(`CREATE TABLE IF NOT EXISTS reactions (
        message_id TEXT NOT NULL,
        emoji      TEXT NOT NULL,
        user_id    TEXT NOT NULL,
        PRIMARY KEY (message_id, emoji, user_id)
      )`);
      const cols = sql.exec<{ name: string }>("PRAGMA table_info(messages)").toArray();
      if (!cols.some((col) => col.name === "reply_to")) {
        sql.exec("ALTER TABLE messages ADD COLUMN reply_to TEXT");
      }
      if (!cols.some((col) => col.name === "pinned_at")) {
        sql.exec("ALTER TABLE messages ADD COLUMN pinned_at INTEGER");
      }
      if (!cols.some((col) => col.name === "poll")) {
        sql.exec("ALTER TABLE messages ADD COLUMN poll TEXT");
      }
      sql.exec(`CREATE TABLE IF NOT EXISTS poll_votes (
        message_id TEXT NOT NULL,
        option     INTEGER NOT NULL,
        user_id    TEXT NOT NULL,
        PRIMARY KEY (message_id, option, user_id)
      )`);
      sql.exec(`CREATE TABLE IF NOT EXISTS reads (
        user_id  TEXT PRIMARY KEY,
        username TEXT NOT NULL,
        up_to    INTEGER NOT NULL
      )`);
    });
  }

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Expected a WebSocket upgrade", { status: 426 });
    }

    const userId = request.headers.get("x-hivvo-user-id");
    const username = request.headers.get("x-hivvo-username");
    const role = request.headers.get("x-hivvo-role") as Role | null;
    const channelId = request.headers.get("x-hivvo-channel") ?? undefined;
    if (!userId || !username || !role) {
      return new Response("Missing identity", { status: 400 });
    }

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];

    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ channelId, userId, username, role } satisfies Attachment);

    this.send(server, {
      type: "history",
      messages: this.loadMessages(LIMITS.historySize),
      reads: this.loadReads(),
    });
    this.broadcastPresence();

    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, raw: string | ArrayBuffer): Promise<void> {
    const who = ws.deserializeAttachment() as Attachment | null;
    if (!who) return;
    if (typeof raw !== "string" || raw.length > MAX_FRAME_CHARS) {
      this.send(ws, { type: "error", error: "invalid_frame" });
      return;
    }

    let event: ClientEvent;
    try {
      event = JSON.parse(raw) as ClientEvent;
    } catch {
      this.send(ws, { type: "error", error: "invalid_json" });
      return;
    }

    switch (event.type) {
      case "send":
        return this.handleSend(ws, who, event.content, event.imageUrl ?? null, event.replyTo ?? null);
      case "typing":
        return this.handleTyping(ws, who);
      case "read":
        return this.handleRead(who, event.upTo);
      case "pin":
        return this.handlePin(ws, who, event.id, event.pinned);
      case "poll":
        return this.handlePoll(ws, who, event.question, event.options, event.multi);
      case "vote":
        return this.handleVote(ws, who, event.id, event.option);
      case "edit":
        return this.handleEdit(ws, who, event.id, event.content);
      case "delete":
        return this.handleDelete(ws, who, event.id);
      case "react":
        return this.handleReact(ws, who, event.id, event.emoji);
      default:
        this.send(ws, { type: "error", error: "unknown_event" });
    }
  }

  /** Called by the Worker when a member is removed from the community. */
  async kickUser(userId: string): Promise<void> {
    for (const ws of this.ctx.getWebSockets()) {
      const who = ws.deserializeAttachment() as Attachment | null;
      if (who?.userId === userId) {
        try {
          ws.close(4003, "kicked");
        } catch {
          // Already closed.
        }
      }
    }
    this.broadcastPresence();
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    this.broadcastPresence(ws);
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    this.broadcastPresence(ws);
  }

  // ---- handlers ---------------------------------------------------------

  /** Called by the Worker for the channel list: last message and unread count. */
  async summary(sinceTs: number, selfUserId: string) {
    const sql = this.ctx.storage.sql;
    const last = sql
      .exec<MessageRow>("SELECT * FROM messages ORDER BY created_at DESC, rowid DESC LIMIT 1")
      .toArray()[0];
    const unread = sql
      .exec<{ n: number }>(
        "SELECT COUNT(*) AS n FROM messages WHERE created_at > ? AND user_id != ?",
        sinceTs,
        selfUserId,
      )
      .one().n;
    return {
      last: last
        ? {
            username: last.username,
            content: last.content.slice(0, 300),
            hasImage: !!last.image_url,
            createdAt: last.created_at,
          }
        : null,
      unread,
    };
  }

  /** Messages containing [query] (case-insensitive), newest first. */
  async search(query: string): Promise<ChatMessage[]> {
    const q = query.trim().slice(0, 100);
    if (!q) return [];
    const escaped = q.replace(/[\\%_]/g, (ch) => "\\" + ch);
    const rows = this.ctx.storage.sql
      .exec<MessageRow>(
        "SELECT * FROM messages WHERE content LIKE ? ESCAPE '\\' ORDER BY created_at DESC, rowid DESC LIMIT 30",
        `%${escaped}%`,
      )
      .toArray();
    return rows.map((row) => this.toMessage(row, {}));
  }

  private loadReads(): ReadMark[] {
    return this.ctx.storage.sql
      .exec<{ user_id: string; username: string; up_to: number }>("SELECT user_id, username, up_to FROM reads")
      .toArray()
      .map((r) => ({ userId: r.user_id, username: r.username, upTo: r.up_to }));
  }

  private handleRead(who: Attachment, rawUpTo: unknown) {
    const upTo = typeof rawUpTo === "number" && Number.isFinite(rawUpTo) ? Math.floor(rawUpTo) : 0;
    if (upTo <= 0) return;
    const sql = this.ctx.storage.sql;
    const current = sql
      .exec<{ up_to: number }>("SELECT up_to FROM reads WHERE user_id = ?", who.userId)
      .toArray()[0];
    if (current && current.up_to >= upTo) return;
    sql.exec(
      `INSERT INTO reads (user_id, username, up_to) VALUES (?, ?, ?)
       ON CONFLICT(user_id) DO UPDATE SET up_to = excluded.up_to, username = excluded.username`,
      who.userId,
      who.username,
      upTo,
    );
    this.broadcast({ type: "read", userId: who.userId, username: who.username, upTo });
  }

  private handlePin(ws: WebSocket, who: Attachment, id: unknown, pinned: unknown) {
    if (who.role !== "owner" && who.role !== "moderator") {
      return this.send(ws, { type: "error", error: "forbidden" });
    }
    if (typeof id !== "string" || !this.rowFor(id)) return this.send(ws, { type: "error", error: "not_found" });
    this.ctx.storage.sql.exec("UPDATE messages SET pinned_at = ? WHERE id = ?", pinned ? Date.now() : null, id);
    const message = this.getMessage(id);
    if (message) this.broadcast({ type: "edited", message });
  }

  private handleTyping(ws: WebSocket, who: Attachment) {
    const payload = JSON.stringify({ type: "typing", userId: who.userId, username: who.username });
    for (const other of this.ctx.getWebSockets()) {
      if (other === ws) continue;
      try {
        other.send(payload);
      } catch {
        // Ignore sockets that are mid-close.
      }
    }
  }

  private handleSend(
    ws: WebSocket,
    who: Attachment,
    rawContent: unknown,
    rawImage: unknown,
    rawReply: unknown = null,
  ) {
    const content = typeof rawContent === "string" ? rawContent.trim() : "";
    const imageUrl = typeof rawImage === "string" && rawImage ? rawImage : null;

    if (content.length > LIMITS.messageLength) {
      return this.send(ws, { type: "error", error: "message_too_long" });
    }
    if (imageUrl && !IMAGE_URL_PATTERN.test(imageUrl)) {
      return this.send(ws, { type: "error", error: "invalid_image" });
    }
    if (!content && !imageUrl) {
      return this.send(ws, { type: "error", error: "empty_message" });
    }

    const replyTo =
      typeof rawReply === "string" && rawReply && this.rowFor(rawReply) ? rawReply : null;

    const id = crypto.randomUUID();
    this.ctx.storage.sql.exec(
      `INSERT INTO messages (id, user_id, username, content, image_url, created_at, reply_to)
       VALUES (?, ?, ?, ?, ?, ?, ?)`,
      id,
      who.userId,
      who.username,
      content,
      imageUrl,
      Date.now(),
      replyTo,
    );

    const message = this.getMessage(id);
    if (message) {
      this.broadcast({ type: "message", message });
      this.recordActivity(message, who.channelId);
    }
  }

  private handlePoll(ws: WebSocket, who: Attachment, rawQuestion: unknown, rawOptions: unknown, rawMulti: unknown) {
    const question = typeof rawQuestion === "string" ? rawQuestion.trim() : "";
    const options = Array.isArray(rawOptions)
      ? rawOptions
          .filter((o): o is string => typeof o === "string")
          .map((o) => o.trim())
          .filter((o) => o.length > 0)
      : [];
    if (
      !question ||
      question.length > LIMITS.messageLength ||
      options.length < LIMITS.pollOptionsMin ||
      options.length > LIMITS.pollOptionsMax ||
      options.some((o) => o.length > LIMITS.pollTextMax)
    ) {
      return this.send(ws, { type: "error", error: "invalid_poll" });
    }

    const id = crypto.randomUUID();
    this.ctx.storage.sql.exec(
      `INSERT INTO messages (id, user_id, username, content, image_url, created_at, poll)
       VALUES (?, ?, ?, ?, NULL, ?, ?)`,
      id,
      who.userId,
      who.username,
      question,
      Date.now(),
      JSON.stringify({ options, multi: rawMulti === true }),
    );
    const message = this.getMessage(id);
    if (message) {
      this.broadcast({ type: "message", message });
      this.recordActivity(message, who.channelId);
    }
  }

  private handleVote(ws: WebSocket, who: Attachment, id: unknown, rawOption: unknown) {
    const row = typeof id === "string" ? this.rowFor(id) : undefined;
    if (!row || !row.poll) return this.send(ws, { type: "error", error: "not_found" });
    const spec = JSON.parse(row.poll) as { options: string[]; multi: boolean };
    const option = typeof rawOption === "number" ? Math.floor(rawOption) : -1;
    if (option < 0 || option >= spec.options.length) return this.send(ws, { type: "error", error: "invalid_vote" });

    const sql = this.ctx.storage.sql;
    const had = sql
      .exec("SELECT 1 AS x FROM poll_votes WHERE message_id = ? AND option = ? AND user_id = ?", row.id, option, who.userId)
      .toArray().length > 0;
    this.ctx.storage.transactionSync(() => {
      if (had) {
        sql.exec("DELETE FROM poll_votes WHERE message_id = ? AND option = ? AND user_id = ?", row.id, option, who.userId);
        return;
      }
      if (!spec.multi) sql.exec("DELETE FROM poll_votes WHERE message_id = ? AND user_id = ?", row.id, who.userId);
      sql.exec("INSERT INTO poll_votes (message_id, option, user_id) VALUES (?, ?, ?)", row.id, option, who.userId);
    });
    const message = this.getMessage(row.id);
    if (message) this.broadcast({ type: "edited", message });
  }

  /** Keeps the per-channel "latest message" row in D1 that the notification inbox reads. */
  private recordActivity(message: ChatMessage, channelId?: string) {
    const channel = channelId ?? this.ctx.id.name;
    if (!channel) return;
    const preview = (message.poll ? `📊 ${message.content}` : message.content || "📷").slice(0, 200);
    this.ctx.waitUntil(
      (async () => {
        try {
          await ensureSchema(this.env.DB);
          await this.env.DB.prepare(
            `INSERT INTO channel_activity (channel_id, last_ts, last_user_id, last_username, last_preview)
             VALUES (?, ?, ?, ?, ?)
             ON CONFLICT(channel_id) DO UPDATE SET last_ts = excluded.last_ts, last_user_id = excluded.last_user_id,
               last_username = excluded.last_username, last_preview = excluded.last_preview`,
          )
            .bind(channel, message.createdAt, message.userId, message.username, preview)
            .run();
        } catch (err) {
          console.error(JSON.stringify({ level: "error", message: String(err), where: "recordActivity" }));
        }
      })(),
    );
  }

  private handleEdit(ws: WebSocket, who: Attachment, id: unknown, rawContent: unknown) {
    const content = typeof rawContent === "string" ? rawContent.trim() : "";
    if (typeof id !== "string" || !content || content.length > LIMITS.messageLength) {
      return this.send(ws, { type: "error", error: "invalid_edit" });
    }

    const existing = this.rowFor(id);
    if (!existing) return this.send(ws, { type: "error", error: "not_found" });
    if (existing.user_id !== who.userId) {
      return this.send(ws, { type: "error", error: "forbidden" });
    }
    if (existing.poll) return this.send(ws, { type: "error", error: "invalid_edit" });

    this.ctx.storage.sql.exec(
      "UPDATE messages SET content = ?, edited_at = ? WHERE id = ?",
      content,
      Date.now(),
      id,
    );

    const message = this.getMessage(id);
    if (message) this.broadcast({ type: "edited", message });
  }

  private handleDelete(ws: WebSocket, who: Attachment, id: unknown) {
    if (typeof id !== "string") return this.send(ws, { type: "error", error: "invalid_delete" });

    const existing = this.rowFor(id);
    if (!existing) return this.send(ws, { type: "error", error: "not_found" });

    const canModerate = who.role === "owner" || who.role === "moderator";
    if (existing.user_id !== who.userId && !canModerate) {
      return this.send(ws, { type: "error", error: "forbidden" });
    }

    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec("DELETE FROM reactions WHERE message_id = ?", id);
      this.ctx.storage.sql.exec("DELETE FROM poll_votes WHERE message_id = ?", id);
      this.ctx.storage.sql.exec("DELETE FROM messages WHERE id = ?", id);
    });
    this.broadcast({ type: "deleted", id });
  }

  private handleReact(ws: WebSocket, who: Attachment, id: unknown, emoji: unknown) {
    if (
      typeof id !== "string" ||
      typeof emoji !== "string" ||
      !(REACTION_EMOJIS as readonly string[]).includes(emoji)
    ) {
      return this.send(ws, { type: "error", error: "invalid_reaction" });
    }
    if (!this.rowFor(id)) return this.send(ws, { type: "error", error: "not_found" });

    const sql = this.ctx.storage.sql;
    const present = sql
      .exec(
        "SELECT 1 AS found FROM reactions WHERE message_id = ? AND emoji = ? AND user_id = ?",
        id,
        emoji,
        who.userId,
      )
      .toArray();

    if (present.length > 0) {
      sql.exec(
        "DELETE FROM reactions WHERE message_id = ? AND emoji = ? AND user_id = ?",
        id,
        emoji,
        who.userId,
      );
    } else {
      sql.exec(
        "INSERT INTO reactions (message_id, emoji, user_id) VALUES (?, ?, ?)",
        id,
        emoji,
        who.userId,
      );
    }

    this.broadcast({ type: "reactions", id, reactions: this.reactionsFor(id) });
  }

  // ---- storage helpers --------------------------------------------------

  private rowFor(id: string): MessageRow | undefined {
    return this.ctx.storage.sql
      .exec<MessageRow>("SELECT * FROM messages WHERE id = ?", id)
      .toArray()[0];
  }

  private reactionsFor(id: string): Record<string, string[]> {
    const rows = this.ctx.storage.sql
      .exec<ReactionRow>("SELECT message_id, emoji, user_id FROM reactions WHERE message_id = ?", id)
      .toArray();
    return groupReactions(rows).get(id) ?? {};
  }

  private getMessage(id: string): ChatMessage | null {
    const row = this.rowFor(id);
    return row ? this.toMessage(row, this.reactionsFor(id)) : null;
  }

  private loadMessages(limit: number): ChatMessage[] {
    const sql = this.ctx.storage.sql;
    const rows = sql
      .exec<MessageRow>(
        `SELECT * FROM (
           SELECT rowid AS rid, * FROM messages ORDER BY created_at DESC, rowid DESC LIMIT ?
         ) ORDER BY created_at ASC, rid ASC`,
        limit,
      )
      .toArray();

    const reactionRows = sql
      .exec<ReactionRow>(
        `SELECT message_id, emoji, user_id FROM reactions WHERE message_id IN (
           SELECT id FROM messages ORDER BY created_at DESC, rowid DESC LIMIT ?
         )`,
        limit,
      )
      .toArray();
    const grouped = groupReactions(reactionRows);

    return rows.map((row) => this.toMessage(row, grouped.get(row.id) ?? {}));
  }


  private replyRef(id: string | null): ReplyRef | null {
    if (!id) return null;
    const row = this.rowFor(id);
    if (!row) return { id, userId: "", username: "", content: "", deleted: true };
    return {
      id,
      userId: row.user_id,
      username: row.username,
      content: row.content.slice(0, 140),
      deleted: false,
    };
  }

  private pollFor(row: MessageRow): Poll | null {
    if (!row.poll) return null;
    const spec = JSON.parse(row.poll) as { options: string[]; multi: boolean };
    const votes = this.ctx.storage.sql
      .exec<{ option: number; user_id: string }>("SELECT option, user_id FROM poll_votes WHERE message_id = ?", row.id)
      .toArray();
    return {
      multi: spec.multi,
      options: spec.options.map((text, i) => ({
        text,
        votes: votes.filter((v) => v.option === i).map((v) => v.user_id),
      })),
    };
  }

  private toMessage(row: MessageRow, reactions: Record<string, string[]>): ChatMessage {
    return {
      id: row.id,
      userId: row.user_id,
      username: row.username,
      content: row.content,
      imageUrl: row.image_url,
      createdAt: row.created_at,
      editedAt: row.edited_at,
      mentions: extractMentions(row.content),
      replyTo: this.replyRef(row.reply_to),
      poll: this.pollFor(row),
      pinnedAt: row.pinned_at ?? null,
      reactions,
    };
  }

  // ---- socket helpers ---------------------------------------------------

  private send(ws: WebSocket, event: ServerEvent) {
    try {
      ws.send(JSON.stringify(event));
    } catch {
      // The socket is already closing; nothing to do.
    }
  }

  private broadcast(event: ServerEvent) {
    const payload = JSON.stringify(event);
    for (const ws of this.ctx.getWebSockets()) {
      try {
        ws.send(payload);
      } catch {
        // Ignore sockets that are mid-close.
      }
    }
  }

  private broadcastPresence(closing?: WebSocket) {
    const online = this.ctx.getWebSockets().filter((ws) => ws !== closing).length;
    this.broadcast({ type: "presence", online });
  }
}

function groupReactions(rows: ReactionRow[]): Map<string, Record<string, string[]>> {
  const out = new Map<string, Record<string, string[]>>();
  for (const row of rows) {
    const perMessage = out.get(row.message_id) ?? {};
    (perMessage[row.emoji] ??= []).push(row.user_id);
    out.set(row.message_id, perMessage);
  }
  return out;
}
