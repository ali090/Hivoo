import { useCallback, useEffect, useState } from "react";
import type { User } from "@hivvo/shared";
import { ApiError, api, getToken, setToken } from "./api";
import { Auth } from "./components/Auth";
import { Shell } from "./components/Shell";

export function App() {
  const [user, setUser] = useState<User | null>(null);
  // "checking" while we validate a saved token so the login form doesn't flash.
  const [checking, setChecking] = useState(() => getToken() !== null);

  useEffect(() => {
    if (!getToken()) return;
    api
      .me()
      .then(({ user }) => setUser(user))
      .catch((error) => {
        // Only drop the session when the server rejected it, not on a network blip.
        if (error instanceof ApiError && error.status === 401) setToken(null);
      })
      .finally(() => setChecking(false));
  }, []);

  const handleLogout = useCallback(() => {
    api.logout().catch(() => undefined);
    setToken(null);
    setUser(null);
  }, []);

  if (checking) return <div className="splash" aria-busy="true" />;
  if (!user) return <Auth onAuthed={setUser} />;
  return <Shell user={user} onLogout={handleLogout} />;
}
