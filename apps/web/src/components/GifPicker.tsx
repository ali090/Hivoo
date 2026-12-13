import { useEffect, useState } from "react";
import type { GifResult } from "@hivvo/shared";
import { ApiError, api } from "../api";
import { usePrefs } from "../prefs";

/** Search/trending GIFs from the server's Giphy proxy. Picking one sends its URL as the message. */
export function GifPicker({ onPick, onClose }: { onPick: (url: string) => void; onClose: () => void }) {
  const { t, err } = usePrefs();
  const [query, setQuery] = useState("");
  const [gifs, setGifs] = useState<GifResult[]>([]);
  const [next, setNext] = useState<number | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // Debounced (re)load whenever the search text changes; empty text shows trending.
  useEffect(() => {
    let alive = true;
    setLoading(true);
    setError(null);
    const timer = window.setTimeout(() => {
      api
        .gifs(query.trim(), 0)
        .then((r) => {
          if (!alive) return;
          setGifs(r.gifs);
          setNext(r.next);
        })
        .catch((e) => alive && setError(err(e instanceof ApiError ? e.code : "generic")))
        .finally(() => alive && setLoading(false));
    }, 300);
    return () => {
      alive = false;
      window.clearTimeout(timer);
    };
  }, [query, err]);

  function loadMore() {
    if (next === null || loading) return;
    setLoading(true);
    api
      .gifs(query.trim(), next)
      .then((r) => {
        setGifs((list) => [...list, ...r.gifs]);
        setNext(r.next);
      })
      .catch((e) => setError(err(e instanceof ApiError ? e.code : "generic")))
      .finally(() => setLoading(false));
  }

  return (
    <div className="gif-picker glass">
      <div className="gif-head">
        <input
          autoFocus
          value={query}
          placeholder={t("searchGifs")}
          onChange={(e) => setQuery(e.target.value)}
          onKeyDown={(e) => e.key === "Escape" && onClose()}
        />
        <button className="icon-btn" onClick={onClose} aria-label={t("cancel")}>✕</button>
      </div>
      {error && <p className="form-error">{error}</p>}
      <div className="gif-grid">
        {gifs.map((g) => (
          <button key={g.id} className="gif-cell" title={g.title} onClick={() => onPick(g.url)}>
            <img src={g.still} alt={g.title} loading="lazy" referrerPolicy="no-referrer" />
          </button>
        ))}
      </div>
      {next !== null && !error && (
        <button className="chip gif-more" disabled={loading} onClick={loadMore}>{t("loadMore")}</button>
      )}
    </div>
  );
}
