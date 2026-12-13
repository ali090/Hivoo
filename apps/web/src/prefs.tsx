import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import { dict, type Key, type Lang } from "./i18n";

type Theme = "dark" | "light";

interface Prefs {
  lang: Lang;
  theme: Theme;
  t: (key: Key) => string;
  /** Translate a server error code (e.g. "email_taken"). */
  err: (code: string) => string;
  toggleLang: () => void;
  toggleTheme: () => void;
  /** Blur adult/sensitive link previews until the user reveals them. */
  blurSensitive: boolean;
  toggleBlurSensitive: () => void;
}

function read(key: string): string | null {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
}

function write(key: string, value: string) {
  try {
    localStorage.setItem(key, value);
  } catch {
    // Storage can be blocked (private mode); preferences just won't persist.
  }
}

function initialLang(): Lang {
  const saved = read("hivvo.lang");
  if (saved === "ar" || saved === "en") return saved;
  return navigator.language.toLowerCase().startsWith("en") ? "en" : "ar";
}

function initialTheme(): Theme {
  const saved = read("hivvo.theme");
  return saved === "light" ? "light" : "dark";
}

const PrefsContext = createContext<Prefs | null>(null);

export function PrefsProvider({ children }: { children: ReactNode }) {
  const [lang, setLang] = useState<Lang>(initialLang);
  const [theme, setTheme] = useState<Theme>(initialTheme);
  const [blurSensitive, setBlurSensitive] = useState<boolean>(() => read("hivvo.blurSensitive") !== "0");

  useEffect(() => {
    const root = document.documentElement;
    root.lang = lang;
    root.dir = lang === "ar" ? "rtl" : "ltr";
    root.dataset.theme = theme;
    write("hivvo.lang", lang);
    write("hivvo.theme", theme);
    write("hivvo.blurSensitive", blurSensitive ? "1" : "0");
  }, [lang, theme, blurSensitive]);

  const t = useCallback((key: Key) => dict[lang][key], [lang]);
  const err = useCallback(
    (code: string) => {
      const key = `err_${code}` as Key;
      return dict[lang][key] ?? dict[lang].err_generic;
    },
    [lang],
  );

  const value = useMemo<Prefs>(
    () => ({
      lang,
      theme,
      t,
      err,
      toggleLang: () => setLang((l) => (l === "ar" ? "en" : "ar")),
      toggleTheme: () => setTheme((m) => (m === "dark" ? "light" : "dark")),
      blurSensitive,
      toggleBlurSensitive: () => setBlurSensitive((v) => !v),
    }),
    [lang, theme, blurSensitive, t, err],
  );

  return <PrefsContext.Provider value={value}>{children}</PrefsContext.Provider>;
}

export function usePrefs(): Prefs {
  const ctx = useContext(PrefsContext);
  if (!ctx) throw new Error("usePrefs must be used inside PrefsProvider");
  return ctx;
}
