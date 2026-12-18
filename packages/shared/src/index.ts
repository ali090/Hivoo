// Types and constants shared by the Hivvo server and web client.

export type Role = "owner" | "moderator" | "member";

export interface User {
  id: string;
  username: string;
}

export interface ServerInfo {
  id: string;
  name: string;
  role: Role;
  inviteCode: string;
}

export interface ChannelInfo {
  id: string;
  serverId: string;
  name: string;
}

export interface Member {
  userId: string;
  username: string;
  role: Role;
  /** Last time the member's app talked to the server (ms), null if never. */
  lastSeen?: number | null;
}

/** A poll attached to a message: who voted for which option. */
export interface Poll {
  options: { text: string; votes: string[] }[];
  multi: boolean;
}

/** An invite link with an optional expiry and use limit. */
export interface InviteInfo {
  code: string;
  createdAt: number;
  expiresAt: number | null;
  maxUses: number | null;
  uses: number;
}

/** A direct-message conversation with another member. */
export interface DmInfo {
  id: string;
  userId: string;
  username: string;
}

/** The message another message is replying to (snapshot shown above the reply). */
export interface ReplyRef {
  id: string;
  userId: string;
  username: string;
  content: string;
  /** True when the original message has been deleted. */
  deleted: boolean;
}

/** How far a member has read a channel (timestamp of the newest message they saw). */
export interface ReadMark {
  userId: string;
  username: string;
  upTo: number;
}

export interface ChatMessage {
  id: string;
  userId: string;
  username: string;
  content: string;
  imageUrl: string | null;
  createdAt: number;
  editedAt: number | null;
  /** Usernames mentioned with @name inside the message. */
  mentions: string[];
  /** When the message was pinned (null = not pinned). */
  pinnedAt?: number | null;
  /** Set when this message is a reply to another one. */
  replyTo?: ReplyRef | null;
  /** Set when this message is a poll (the content is the question). */
  poll?: Poll | null;
  /** emoji -> ids of the users who reacted with it */
  reactions: Record<string, string[]>;
}

/** Events the client sends over the channel WebSocket. */
export type ClientEvent =
  | { type: "send"; content: string; imageUrl?: string | null; replyTo?: string | null }
  | { type: "typing" }
  | { type: "read"; upTo: number }
  | { type: "pin"; id: string; pinned: boolean }
  | { type: "poll"; question: string; options: string[]; multi?: boolean }
  | { type: "vote"; id: string; option: number }
  | { type: "edit"; id: string; content: string }
  | { type: "delete"; id: string }
  | { type: "react"; id: string; emoji: string };

/** Events the channel Durable Object sends to clients. */
export type ServerEvent =
  | { type: "history"; messages: ChatMessage[]; reads?: ReadMark[] }
  | { type: "read"; userId: string; username: string; upTo: number }
  | { type: "message"; message: ChatMessage }
  | { type: "edited"; message: ChatMessage }
  | { type: "deleted"; id: string }
  | { type: "reactions"; id: string; reactions: Record<string, string[]> }
  | { type: "presence"; online: number }
  | { type: "typing"; userId: string; username: string }
  | { type: "error"; error: string };

/** Result of GET /api/preview?url=... (link preview for a URL found in a message). */
export interface LinkPreview {
  url: string;
  title: string | null;
  description: string | null;
  image: string | null;
  siteName: string | null;
  /** Direct playable video file (mp4/webm). Preferred: no ads, native player. */
  videoUrl: string | null;
  /** https iframe player URL, used when there is no direct video. */
  embedUrl: string | null;
  width: number | null;
  height: number | null;
  /** Adult/sensitive content: clients blur it until the user reveals it. */
  sensitive: boolean;
}

/** One GIF from GET /api/gifs. */
export interface GifResult {
  id: string;
  title: string;
  /** Animated GIF to send (the URL itself is the message). */
  url: string;
  /** Still frame for the picker grid. */
  still: string;
  width: number;
  height: number;
}

/** A message whose whole content is a GIF link is shown as an inline animated GIF. */
export const GIF_URL_PATTERN = /^https:\/\/media\d*\.giphy\.com\/\S+\.(gif|webp)(\?\S*)?$/i;

export const REACTION_EMOJIS = ["👍", "❤️", "😂", "😮", "😢", "🔥"] as const;

export const LIMITS = {
  messageLength: 4000,
  historySize: 100,
  usernameMin: 3,
  usernameMax: 20,
  passwordMin: 8,
  nameMax: 40,
  uploadBytes: 5 * 1024 * 1024,
  pollOptionsMin: 2,
  pollOptionsMax: 8,
  pollTextMax: 80,
} as const;

/** Matches @username mentions. Usernames allow letters (any language), digits and "_". */
export const MENTION_PATTERN = /@([\p{L}\p{N}_]{3,20})/gu;
export const USERNAME_PATTERN = /^[\p{L}\p{N}_]{3,20}$/u;

export function extractMentions(text: string): string[] {
  const found = new Set<string>();
  for (const match of text.matchAll(MENTION_PATTERN)) {
    if (match[1]) found.add(match[1]);
  }
  return [...found];
}

export const IMAGE_URL_PATTERN = /^\/api\/files\/[A-Za-z0-9-]+\.(png|jpe?g|gif|webp)$/;
