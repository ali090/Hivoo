import { GifPicker } from "./GifPicker";
import { LinkPreviewCard } from "./LinkPreview";
import { Fragment, useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent, type ReactNode } from "react";
import {
  GIF_URL_PATTERN,
  LIMITS,
  MENTION_PATTERN,
  REACTION_EMOJIS,
  type ChannelInfo,
  type ChatMessage,
  type Member,
  type Role,
  type User,
} from "@hivvo/shared";
import { ApiError, api } from "../api";
import { usePrefs } from "../prefs";
import { useChannel } from "../useChannel";

interface ChatProps {
  channel: ChannelInfo | null;
  user: User;
  role: Role;
  members: Member[];
  onRefreshMembers: () => void;
  onChangeRole: (member: Member, role: "moderator" | "member") => void;
  onKick: (member: Member) => void;
  onKicked: () => void;
  onIncoming: (message: ChatMessage) => void;
  onBack: () => void;
}

export function Chat({ channel, user, role, members, onRefreshMembers, onChangeRole, onKick, onKicked, onIncoming, onBack }: ChatProps) {
  const { t, err, lang } = usePrefs();
  const { messages, online, status, error, clearError, send } = useChannel(channel?.id ?? null, onIncoming, onKicked);
  const [membersOpen, setMembersOpen] = useState(false);

  const listRef = useRef<HTMLDivElement>(null);
  const stickToBottom = useRef(true);

  useLayoutEffect(() => {
    const el = listRef.current;
    if (el && stickToBottom.current) el.scrollTop = el.scrollHeight;
  }, [messages]);

  const canModerate = role === "owner" || role === "moderator";
  const timeFormat = new Intl.DateTimeFormat(lang, { hour: "2-digit", minute: "2-digit" });
  const dayFormat = new Intl.DateTimeFormat(lang, { weekday: "long", day: "numeric", month: "long" });

  if (!channel) {
    return (
      <section className="chat glass empty-chat">
        <button className="icon-btn back" onClick={onBack} title={t("back")}>←</button>
        <p>{t("selectChannel")}</p>
      </section>
    );
  }

  let lastDay = "";
  const rows: ReactNode[] = [];
  for (const message of messages) {
    const day = dayFormat.format(message.createdAt);
    if (day !== lastDay) {
      lastDay = day;
      rows.push(<div key={`day-${message.id}`} className="day-sep"><span>{day}</span></div>);
    }
    rows.push(
      <Bubble
        key={message.id}
        message={message}
        mine={message.userId === user.id}
        meId={user.id}
        canDelete={message.userId === user.id || canModerate}
        time={timeFormat.format(message.createdAt)}
        onSend={send}
      />,
    );
  }

  return (
    <section className="chat glass">
      <header className="chat-head">
        <button className="icon-btn back" onClick={onBack} title={t("back")}>←</button>
        <div className="chat-title">
          <strong># <bdi>{channel.name}</bdi></strong>
          <small>
            {status === "open" ? `${online} ${t("online")}` : status === "connecting" ? t("connecting") : t("reconnecting")}
          </small>
        </div>
        <button
          className={`chip${membersOpen ? " active" : ""}`}
          onClick={() => {
            if (!membersOpen) onRefreshMembers();
            setMembersOpen((open) => !open);
          }}
        >
          {t("members")} · {members.length}
        </button>
      </header>

      <div className="chat-body">
        <div
          className="messages"
          ref={listRef}
          onScroll={(e) => {
            const el = e.currentTarget;
            stickToBottom.current = el.scrollHeight - el.scrollTop - el.clientHeight < 80;
          }}
        >
          {messages.length === 0 && status === "open" && <p className="empty-hint">{t("emptyChannel")}</p>}
          {rows}
        </div>

        {membersOpen && (
          <aside className="members glass">
            <h3>{t("members")}</h3>
            <ul>
              {members.map((m) => (
                <li key={m.userId}>
                  <div className="avatar small">{Array.from(m.username)[0]?.toUpperCase()}</div>
                  <div className="member-info">
                    <span dir="auto">{m.username}</span>
                    <small>{m.role === "owner" ? t("roleOwner") : m.role === "moderator" ? t("roleModerator") : t("roleMember")}</small>
                  </div>
                  {role === "owner" && m.role !== "owner" && (
                    <button
                      className="chip"
                      onClick={() => onChangeRole(m, m.role === "moderator" ? "member" : "moderator")}
                    >
                      {m.role === "moderator" ? t("removeModerator") : t("makeModerator")}
                    </button>
                  )}
                  {m.userId !== user.id &&
                    ((role === "owner" && m.role !== "owner") || (role === "moderator" && m.role === "member")) && (
                      <button className="chip danger" onClick={() => onKick(m)}>
                        {t("kick")}
                      </button>
                    )}
                </li>
              ))}
            </ul>
          </aside>
        )}
      </div>

      {error && (
        <div className="inline-error" role="alert" onClick={clearError}>
          {err(error)}
        </div>
      )}

      <Composer channelName={channel.name} disabled={status !== "open"} onSend={send} onForceScroll={() => (stickToBottom.current = true)} />
    </section>
  );
}

// ---- message bubble ------------------------------------------------------

interface BubbleProps {
  message: ChatMessage;
  mine: boolean;
  meId: string;
  canDelete: boolean;
  time: string;
  onSend: (event: Parameters<ReturnType<typeof useChannel>["send"]>[0]) => boolean;
}

function Bubble({ message, mine, meId, canDelete, time, onSend }: BubbleProps) {
  const { t } = usePrefs();
  const [editing, setEditing] = useState(false);
  const [draft, setDraft] = useState(message.content);
  const [pickerOpen, setPickerOpen] = useState(false);

  function saveEdit() {
    const next = draft.trim();
    if (next && next !== message.content) onSend({ type: "edit", id: message.id, content: next });
    setEditing(false);
  }

  function onEditKey(event: KeyboardEvent<HTMLTextAreaElement>) {
    if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) {
      event.preventDefault();
      saveEdit();
    } else if (event.key === "Escape") {
      setEditing(false);
    }
  }

  const isGif = GIF_URL_PATTERN.test(message.content.trim());
  const reactions = Object.entries(message.reactions).filter(([, ids]) => ids.length > 0);

  return (
    <article className={`bubble-row${mine ? " mine" : ""}`}>
      <div className="bubble">
        {!mine && <span className="author" dir="auto">{message.username}</span>}

        {message.imageUrl && (
          <a href={message.imageUrl} target="_blank" rel="noopener noreferrer">
            <img className="attachment" src={message.imageUrl} alt="" loading="lazy" />
          </a>
        )}

        {editing ? (
          <div className="edit-box">
            <textarea autoFocus dir="auto" value={draft} maxLength={LIMITS.messageLength} onChange={(e) => setDraft(e.target.value)} onKeyDown={onEditKey} />
            <div className="edit-actions">
              <button className="chip" onClick={() => setEditing(false)}>{t("cancel")}</button>
              <button className="chip active" onClick={saveEdit}>{t("save")}</button>
            </div>
          </div>
        ) : (
          isGif ? (
            <img className="gif-message" src={message.content.trim()} alt="GIF" loading="lazy" referrerPolicy="no-referrer" />
          ) : (
            message.content && <p className="text" dir="auto">{renderContent(message.content)}</p>
          )
        )}

        {!editing && !isGif && <LinkPreviewCard content={message.content} />}

        <span className="meta">
          {message.editedAt && <em>{t("edited")}</em>}
          {time}
        </span>

        {reactions.length > 0 && (
          <div className="reactions">
            {reactions.map(([emoji, ids]) => (
              <button
                key={emoji}
                className={`reaction${ids.includes(meId) ? " on" : ""}`}
                onClick={() => onSend({ type: "react", id: message.id, emoji })}
              >
                {emoji} {ids.length}
              </button>
            ))}
          </div>
        )}

        {!editing && (
          <div className="bubble-actions">
            <button className="icon-btn" title={t("react")} onClick={() => setPickerOpen((v) => !v)}>☺</button>
            {mine && message.content && (
              <button className="icon-btn" title={t("edit")} onClick={() => { setDraft(message.content); setEditing(true); }}>✎</button>
            )}
            {canDelete && (
              <button className="icon-btn" title={t("delete")} onClick={() => onSend({ type: "delete", id: message.id })}>🗑</button>
            )}
            {pickerOpen && (
              <div className="emoji-picker glass">
                {REACTION_EMOJIS.map((emoji) => (
                  <button
                    key={emoji}
                    onClick={() => {
                      onSend({ type: "react", id: message.id, emoji });
                      setPickerOpen(false);
                    }}
                  >
                    {emoji}
                  </button>
                ))}
              </div>
            )}
          </div>
        )}
      </div>
    </article>
  );
}

/** Wraps @mentions in highlighted spans; everything else stays plain text (React escapes it). */
function renderContent(content: string): ReactNode {
  const parts: ReactNode[] = [];
  let last = 0;
  for (const match of content.matchAll(MENTION_PATTERN)) {
    const start = match.index ?? 0;
    if (start > last) parts.push(content.slice(last, start));
    parts.push(<span key={start} className="mention">{match[0]}</span>);
    last = start + match[0].length;
  }
  if (last < content.length) parts.push(content.slice(last));
  return parts.map((part, i) => <Fragment key={i}>{part}</Fragment>);
}

// ---- composer ------------------------------------------------------------

interface ComposerProps {
  channelName: string;
  disabled: boolean;
  onSend: (event: { type: "send"; content: string; imageUrl: string | null }) => boolean;
  onForceScroll: () => void;
}

function Composer({ channelName, disabled, onSend, onForceScroll }: ComposerProps) {
  const { t, err } = usePrefs();
  const [text, setText] = useState("");
  const [imageUrl, setImageUrl] = useState<string | null>(null);
  const [uploading, setUploading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const areaRef = useRef<HTMLTextAreaElement>(null);
  const [gifOpen, setGifOpen] = useState(false);

  useEffect(() => {
    const el = areaRef.current;
    if (!el) return;
    el.style.height = "auto";
    // scrollHeight is 0 while the pane is hidden (mobile); keep the CSS default then.
    if (el.scrollHeight > 0) el.style.height = `${Math.min(el.scrollHeight, 160)}px`;
  }, [text]);

  function submit() {
    if (disabled || uploading || (!text.trim() && !imageUrl)) return;
    if (onSend({ type: "send", content: text, imageUrl })) {
      onForceScroll();
      setText("");
      setImageUrl(null);
    }
  }

  async function pickFile(file: File | undefined) {
    if (!file) return;
    setUploading(true);
    setError(null);
    try {
      setImageUrl(await api.upload(file));
    } catch (e) {
      setError(err(e instanceof ApiError ? e.code : "generic"));
    } finally {
      setUploading(false);
      if (fileRef.current) fileRef.current.value = "";
    }
  }

  function onKey(event: KeyboardEvent<HTMLTextAreaElement>) {
    if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) {
      event.preventDefault();
      submit();
    }
  }

  return (
    <div className="composer">
      {gifOpen && (
        <GifPicker
          onClose={() => setGifOpen(false)}
          onPick={(url) => {
            if (onSend({ type: "send", content: url, imageUrl: null })) {
              onForceScroll();
              setGifOpen(false);
            }
          }}
        />
      )}
      {(imageUrl || uploading || error) && (
        <div className="composer-preview">
          {uploading && <span>{t("uploading")}</span>}
          {error && <span className="form-error">{error}</span>}
          {imageUrl && (
            <>
              <img src={imageUrl} alt="" />
              <button className="chip" onClick={() => setImageUrl(null)}>{t("removeImage")}</button>
            </>
          )}
        </div>
      )}
      <div className="composer-row">
        <input ref={fileRef} type="file" accept="image/png,image/jpeg,image/gif,image/webp" hidden onChange={(e) => pickFile(e.target.files?.[0])} />
        <button className="icon-btn" title={t("attach")} onClick={() => fileRef.current?.click()}>📎</button>
        <button className={`icon-btn gif-btn${gifOpen ? " on" : ""}`} title={t("gif")} onClick={() => setGifOpen((v) => !v)}>GIF</button>
        <textarea
          ref={areaRef}
          rows={1}
          dir="auto"
          value={text}
          maxLength={LIMITS.messageLength}
          placeholder={`${t("messagePlaceholder")} #${channelName}`}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={onKey}
        />
        <button className="btn primary send" disabled={disabled || uploading || (!text.trim() && !imageUrl)} onClick={submit}>
          {t("send")}
        </button>
      </div>
    </div>
  );
}
