import { useState, type FormEvent } from "react";
import { LIMITS, type User } from "@hivvo/shared";
import { ApiError, api, setToken } from "../api";
import { usePrefs } from "../prefs";
import { Logo } from "./Logo";

export function Auth({ onAuthed }: { onAuthed: (user: User) => void }) {
  const { t, err, lang, theme, toggleLang, toggleTheme } = usePrefs();
  const [mode, setMode] = useState<"login" | "register">("login");
  const [email, setEmail] = useState("");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const result =
        mode === "login"
          ? await api.login(email, password)
          : await api.register(email, username, password);
      setToken(result.token);
      onAuthed(result.user);
    } catch (e) {
      setError(err(e instanceof ApiError ? e.code : "generic"));
    } finally {
      setBusy(false);
    }
  }

  return (
    <main className="auth">
      <div className="auth-tools">
        <button className="chip" onClick={toggleLang}>{t("otherLanguage")}</button>
        <button className="chip" onClick={toggleTheme}>
          {theme === "dark" ? t("lightMode") : t("darkMode")}
        </button>
      </div>

      <form className="auth-card glass" onSubmit={submit} lang={lang}>
        <div className="brand">
          <Logo size={44} />
          <h1>Hivvo</h1>
        </div>
        <p className="tagline">{t("tagline")}</p>

        <label>
          <span>{t("email")}</span>
          <input
            type="email"
            autoComplete="email"
            required
            dir="ltr"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
        </label>

        {mode === "register" && (
          <label>
            <span>{t("username")}</span>
            <input
              autoComplete="username"
              required
              dir="ltr"
              minLength={LIMITS.usernameMin}
              maxLength={LIMITS.usernameMax}
              value={username}
              onChange={(e) => setUsername(e.target.value)}
            />
          </label>
        )}

        <label>
          <span>{t("password")}</span>
          <input
            type="password"
            autoComplete={mode === "login" ? "current-password" : "new-password"}
            required
            dir="ltr"
            minLength={mode === "register" ? LIMITS.passwordMin : undefined}
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </label>

        {error && <p className="form-error" role="alert">{error}</p>}

        <button className="btn primary" type="submit" disabled={busy}>
          {mode === "login" ? t("login") : t("register")}
        </button>
        <button
          className="link"
          type="button"
          onClick={() => {
            setMode(mode === "login" ? "register" : "login");
            setError(null);
          }}
        >
          {mode === "login" ? t("toRegister") : t("toLogin")}
        </button>
      </form>
    </main>
  );
}
