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
  /** emoji -> ids of the users who reacted with it */
  reactions: Record<string, string[]>;
}

/** Events the client sends over the channel WebSocket. */
export type ClientEvent =
  | { type: "send"; content: string; imageUrl?: string | null }
  | { type: "edit"; id: string; content: string }
  | { type: "delete"; id: string }
  | { type: "react"; id: string; emoji: string };

/** Events the channel Durable Object sends to clients. */
export type ServerEvent =
  | { type: "history"; messages: ChatMessage[] }
  | { type: "message"; message: ChatMessage }
  | { type: "edited"; message: ChatMessage }
  | { type: "deleted"; id: string }
  | { type: "reactions"; id: string; reactions: Record<string, string[]> }
  | { type: "presence"; online: number }
  | { type: "error"; error: string };

export const REACTION_EMOJIS = ["👍", "❤️", "😂", "😮", "😢", "🔥"] as const;

export const LIMITS = {
  messageLength: 4000,
  historySize: 100,
  usernameMin: 3,
  usernameMax: 20,
  passwordMin: 8,
  nameMax: 40,
  uploadBytes: 5 * 1024 * 1024,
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
