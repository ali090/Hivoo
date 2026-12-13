import { useCallback, useEffect, useRef, useState } from "react";
import type { ChatMessage, ClientEvent, ServerEvent } from "@hivvo/shared";
import { getToken } from "./api";

export type SocketStatus = "connecting" | "open" | "closed";

/**
 * Connects to a channel's Durable Object over WebSocket, keeps the message list
 * in sync, and reconnects with exponential backoff when the connection drops.
 */
export function useChannel(
  channelId: string | null,
  onIncoming: (message: ChatMessage) => void,
  onKicked?: () => void,
) {
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [online, setOnline] = useState(0);
  const [status, setStatus] = useState<SocketStatus>("closed");
  const [error, setError] = useState<string | null>(null);

  const socketRef = useRef<WebSocket | null>(null);
  const kickedRef = useRef(onKicked);
  useEffect(() => {
    kickedRef.current = onKicked;
  }, [onKicked]);
  const incomingRef = useRef(onIncoming);
  useEffect(() => {
    incomingRef.current = onIncoming;
  }, [onIncoming]);

  useEffect(() => {
    setMessages([]);
    setOnline(0);
    setError(null);
    if (!channelId) {
      setStatus("closed");
      return;
    }

    let disposed = false;
    let attempt = 0;
    let timer: number | undefined;

    const connect = () => {
      const token = getToken();
      if (!token) return;

      setStatus("connecting");
      const scheme = location.protocol === "https:" ? "wss" : "ws";
      const ws = new WebSocket(`${scheme}://${location.host}/api/channels/${channelId}/ws?token=${token}`);
      socketRef.current = ws;

      ws.onopen = () => {
        attempt = 0;
        setStatus("open");
      };

      ws.onmessage = (event) => {
        let data: ServerEvent;
        try {
          data = JSON.parse(String(event.data)) as ServerEvent;
        } catch {
          return;
        }

        switch (data.type) {
          case "history":
            setMessages(data.messages);
            break;
          case "message":
            setMessages((list) => [...list, data.message]);
            incomingRef.current(data.message);
            break;
          case "edited":
            setMessages((list) => list.map((m) => (m.id === data.message.id ? data.message : m)));
            break;
          case "deleted":
            setMessages((list) => list.filter((m) => m.id !== data.id));
            break;
          case "reactions":
            setMessages((list) =>
              list.map((m) => (m.id === data.id ? { ...m, reactions: data.reactions } : m)),
            );
            break;
          case "presence":
            setOnline(data.online);
            break;
          case "error":
            setError(data.error);
            break;
        }
      };

      ws.onclose = (event) => {
        if (socketRef.current === ws) socketRef.current = null;
        if (disposed) return;
        setStatus("closed");
        // 4003: the server removed us from this community. Do not reconnect.
        if (event.code === 4003) {
          kickedRef.current?.();
          return;
        }
        attempt += 1;
        timer = window.setTimeout(connect, Math.min(1000 * 2 ** attempt, 15_000));
      };
    };

    connect();

    return () => {
      disposed = true;
      window.clearTimeout(timer);
      socketRef.current?.close();
      socketRef.current = null;
    };
  }, [channelId]);

  const send = useCallback((event: ClientEvent): boolean => {
    const ws = socketRef.current;
    if (!ws || ws.readyState !== WebSocket.OPEN) return false;
    ws.send(JSON.stringify(event));
    return true;
  }, []);

  const clearError = useCallback(() => setError(null), []);

  return { messages, online, status, error, clearError, send };
}
