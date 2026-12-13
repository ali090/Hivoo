import { useCallback, useEffect, useState, type FormEvent } from "react";
import { LIMITS, type ChannelInfo, type ChatMessage, type Member, type Role, type ServerInfo, type User } from "@hivvo/shared";
import { ApiError, api } from "../api";
import { usePrefs } from "../prefs";
import { Chat } from "./Chat";
import { Logo } from "./Logo";
import { Modal } from "./Modal";
import { QrModal } from "./QrModal";

const PENDING_INVITE_KEY = "hivvo.pendingInvite";

/** Reads (and clears) an invite code saved by App when the page was opened on /join/CODE. */
function takePendingInvite(): string | null {
  try {
    const code = sessionStorage.getItem(PENDING_INVITE_KEY);
    sessionStorage.removeItem(PENDING_INVITE_KEY);
    return code;
  } catch {
    return null;
  }
}

interface ShellProps {
  user: User;
  onLogout: () => void;
}

type ModalKind = "server" | "channel" | "qr" | null;

export function Shell({ user, onLogout }: ShellProps) {
  const { t, err, theme, toggleLang, toggleTheme, blurSensitive, toggleBlurSensitive } = usePrefs();

  const [servers, setServers] = useState<ServerInfo[]>([]);
  const [serverId, setServerId] = useState<string | null>(null);
  const [channels, setChannels] = useState<ChannelInfo[]>([]);
  const [channelId, setChannelId] = useState<string | null>(null);
  const [members, setMembers] = useState<Member[]>([]);
  const [modal, setModal] = useState<ModalKind>(null);
  const [mobileView, setMobileView] = useState<"nav" | "chat">("nav");
  const [toast, setToast] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);
  const [notifyState, setNotifyState] = useState<NotificationPermission | "unsupported">(
    "Notification" in window ? Notification.permission : "unsupported",
  );

  const showError = useCallback(
    (e: unknown) => setToast(err(e instanceof ApiError ? e.code : "generic")),
    [err],
  );

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 4500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  // Load the user's communities once.
  useEffect(() => {
    api
      .servers()
      .then(({ servers }) => {
        setServers(servers);
        setServerId((current) => current ?? servers[0]?.id ?? null);
      })
      .catch(showError);
  }, [showError]);

  // Load channels + members whenever the active community changes.
  useEffect(() => {
    setChannels([]);
    setChannelId(null);
    setMembers([]);
    if (!serverId) return;

    let cancelled = false;
    api
      .channels(serverId)
      .then(({ channels }) => {
        if (cancelled) return;
        setChannels(channels);
        setChannelId(channels[0]?.id ?? null);
      })
      .catch(showError);
    api
      .members(serverId)
      .then(({ members }) => !cancelled && setMembers(members))
      .catch(showError);
    return () => {
      cancelled = true;
    };
  }, [serverId, showError]);

  const server = servers.find((s) => s.id === serverId) ?? null;
  const channel = channels.find((c) => c.id === channelId) ?? null;
  const role: Role = server?.role ?? "member";
  const canManageChannels = role === "owner" || role === "moderator";

  const refreshMembers = useCallback(() => {
    if (!serverId) return;
    api.members(serverId).then(({ members }) => setMembers(members)).catch(showError);
  }, [serverId, showError]);

  const handleIncoming = useCallback(
    (message: ChatMessage) => {
      if (message.userId === user.id) return;
      const mentioned = message.mentions.some((m) => m.toLowerCase() === user.username.toLowerCase());
      if (!mentioned) return;

      const text = `${message.username} ${t("mentionedYou")}`;
      setToast(text);
      if ("Notification" in window && Notification.permission === "granted" && document.hidden) {
        new Notification("Hivvo", { body: `${text}: ${message.content.slice(0, 120)}` });
      }
    },
    [t, user],
  );

  async function enableNotifications() {
    if (!("Notification" in window)) return;
    setNotifyState(await Notification.requestPermission());
  }

  async function copyInvite() {
    if (!server) return;
    try {
      await navigator.clipboard.writeText(server.inviteCode);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      setToast(server.inviteCode);
    }
  }

  async function changeRole(member: Member, next: "moderator" | "member") {
    if (!serverId) return;
    try {
      await api.setRole(serverId, member.userId, next);
      refreshMembers();
    } catch (e) {
      showError(e);
    }
  }

  async function kickMember(member: Member) {
    if (!serverId || !window.confirm(`${member.username}\n${t("kickConfirm")}`)) return;
    try {
      await api.kickMember(serverId, member.userId);
      refreshMembers();
    } catch (e) {
      showError(e);
    }
  }

  // The server closed our socket because we were removed from the active community.
  const handleKicked = useCallback(() => {
    setToast(t("kickedNotice"));
    api
      .servers()
      .then(({ servers }) => {
        setServers(servers);
        setServerId((current) => (servers.some((s) => s.id === current) ? current : (servers[0]?.id ?? null)));
      })
      .catch(showError);
  }, [t, showError]);

  // Invite link (/join/CODE) opened before or after logging in: join once the shell is ready.
  useEffect(() => {
    const code = takePendingInvite();
    if (!code) return;
    api
      .joinServer(code)
      .then(({ server: joined }) => {
        enterServer(joined);
        setToast(t("inviteJoined"));
      })
      .catch(showError);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function enterServer(info: ServerInfo) {
    setServers((list) => (list.some((s) => s.id === info.id) ? list : [...list, info]));
    setServerId(info.id);
    setModal(null);
  }

  return (
    <div className={`shell view-${mobileView}`}>
      <nav className="rail glass" aria-label="Communities">
        <div className="rail-logo"><Logo size={30} /></div>
        {servers.map((s) => (
          <button
            key={s.id}
            className={`rail-item${s.id === serverId ? " active" : ""}`}
            title={s.name}
            onClick={() => setServerId(s.id)}
          >
            {Array.from(s.name)[0]?.toUpperCase()}
          </button>
        ))}
        <button className="rail-item add" title={t("createServer")} onClick={() => setModal("server")}>
          +
        </button>
      </nav>

      <aside className="channels glass">
        {server ? (
          <>
            <header className="channels-head">
              <strong dir="auto">{server.name}</strong>
              <span className="head-actions">
                <button className="chip" onClick={copyInvite}>
                  {copied ? t("copied") : t("copyInvite")}
                </button>
                <button className="chip" title={t("qrTitle")} onClick={() => setModal("qr")}>QR</button>
              </span>
            </header>

            <div className="section-title">
              <span>{t("channels")}</span>
              {canManageChannels && (
                <button className="icon-btn" title={t("newChannel")} onClick={() => setModal("channel")}>
                  +
                </button>
              )}
            </div>

            <ul className="channel-list">
              {channels.map((c) => (
                <li key={c.id}>
                  <button
                    className={`channel-item${c.id === channelId ? " active" : ""}`}
                    onClick={() => {
                      setChannelId(c.id);
                      setMobileView("chat");
                    }}
                  >
                    <span className="hash">#</span>
                    <span dir="auto">{c.name}</span>
                  </button>
                </li>
              ))}
            </ul>
          </>
        ) : (
          <div className="empty-nav">
            <p>{t("noServers")}</p>
            <button className="btn primary" onClick={() => setModal("server")}>
              {t("createServer")}
            </button>
          </div>
        )}

        <footer className="user-panel">
          <div className="avatar">{Array.from(user.username)[0]?.toUpperCase()}</div>
          <span className="user-name" dir="auto">{user.username}</span>
          <div className="user-actions">
            {notifyState === "default" && (
              <button className="icon-btn" title={t("notifications")} onClick={enableNotifications}>🔔</button>
            )}
            <button className="icon-btn" title={t("otherLanguage")} onClick={toggleLang}>🌐</button>
            <button
              className="icon-btn"
              title={theme === "dark" ? t("lightMode") : t("darkMode")}
              onClick={toggleTheme}
            >
              {theme === "dark" ? "☀️" : "🌙"}
            </button>
            <button
              className="icon-btn"
              title={blurSensitive ? t("blurOn") : t("blurOff")}
              onClick={toggleBlurSensitive}
            >
              {blurSensitive ? "🙈" : "👁️"}
            </button>
            <button className="icon-btn" title={t("logout")} onClick={onLogout}>🚪</button>
          </div>
        </footer>
      </aside>

      <Chat
        key={channelId ?? "none"}
        channel={channel}
        user={user}
        role={role}
        members={members}
        onRefreshMembers={refreshMembers}
        onChangeRole={changeRole}
        onKick={kickMember}
        onKicked={handleKicked}
        onIncoming={handleIncoming}
        onBack={() => setMobileView("nav")}
      />

      {modal === "qr" && server && <QrModal code={server.inviteCode} name={server.name} onClose={() => setModal(null)} />}
      {modal === "server" && <ServerModal onClose={() => setModal(null)} onDone={enterServer} />}
      {modal === "channel" && serverId && (
        <ChannelModal
          serverId={serverId}
          onClose={() => setModal(null)}
          onDone={(created) => {
            setChannels((list) => [...list, created]);
            setChannelId(created.id);
            setModal(null);
          }}
        />
      )}

      {toast && <div className="toast glass" role="status">{toast}</div>}
    </div>
  );
}

function ServerModal({ onClose, onDone }: { onClose: () => void; onDone: (s: ServerInfo) => void }) {
  const { t, err } = usePrefs();
  const [tab, setTab] = useState<"create" | "join">("create");
  const [value, setValue] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const { server } = tab === "create" ? await api.createServer(value) : await api.joinServer(value);
      onDone(server);
    } catch (e) {
      setError(err(e instanceof ApiError ? e.code : "generic"));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Modal title={tab === "create" ? t("createServer") : t("joinServer")} onClose={onClose}>
      <div className="tabs">
        <button className={tab === "create" ? "active" : ""} onClick={() => setTab("create")} type="button">
          {t("createServer")}
        </button>
        <button className={tab === "join" ? "active" : ""} onClick={() => setTab("join")} type="button">
          {t("joinServer")}
        </button>
      </div>
      <form onSubmit={submit}>
        <label>
          <span>{tab === "create" ? t("serverName") : t("inviteCode")}</span>
          <input
            autoFocus
            required
            dir={tab === "join" ? "ltr" : "auto"}
            maxLength={tab === "create" ? LIMITS.nameMax : 8}
            value={value}
            onChange={(e) => setValue(e.target.value)}
          />
        </label>
        {error && <p className="form-error" role="alert">{error}</p>}
        <div className="modal-actions">
          <button type="button" className="btn" onClick={onClose}>{t("cancel")}</button>
          <button type="submit" className="btn primary" disabled={busy}>
            {tab === "create" ? t("create") : t("join")}
          </button>
        </div>
      </form>
    </Modal>
  );
}

function ChannelModal({
  serverId,
  onClose,
  onDone,
}: {
  serverId: string;
  onClose: () => void;
  onDone: (c: ChannelInfo) => void;
}) {
  const { t, err } = usePrefs();
  const [name, setName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const { channel } = await api.createChannel(serverId, name);
      onDone(channel);
    } catch (e) {
      setError(err(e instanceof ApiError ? e.code : "generic"));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Modal title={t("newChannel")} onClose={onClose}>
      <form onSubmit={submit}>
        <label>
          <span>{t("channelName")}</span>
          <input autoFocus required dir="auto" maxLength={LIMITS.nameMax} value={name} onChange={(e) => setName(e.target.value)} />
        </label>
        {error && <p className="form-error" role="alert">{error}</p>}
        <div className="modal-actions">
          <button type="button" className="btn" onClick={onClose}>{t("cancel")}</button>
          <button type="submit" className="btn primary" disabled={busy}>{t("create")}</button>
        </div>
      </form>
    </Modal>
  );
}
