import { useEffect, useState } from "react";
import type { LinkPreview } from "@hivvo/shared";
import { api } from "../api";
import { usePrefs } from "../prefs";

const URL_PATTERN = /https?:\/\/[^\s<>"']+/i;

/** First link in a message, without trailing punctuation. */
function firstUrl(content: string): string | null {
  const match = URL_PATTERN.exec(content);
  if (!match) return null;
  return match[0].replace(/[).,!?؟،;:'"]+$/u, "");
}

// One request per URL per page load, shared by every message that contains it.
const cache = new Map<string, Promise<LinkPreview | null>>();

function loadPreview(url: string): Promise<LinkPreview | null> {
  let pending = cache.get(url);
  if (!pending) {
    pending = api
      .preview(url)
      .then((r) => r.preview)
      .catch(() => null);
    cache.set(url, pending);
  }
  return pending;
}

export function LinkPreviewCard({ content }: { content: string }) {
  const url = firstUrl(content);
  const [preview, setPreview] = useState<LinkPreview | null>(null);

  useEffect(() => {
    setPreview(null);
    if (!url) return;
    let alive = true;
    loadPreview(url).then((p) => {
      if (alive) setPreview(p);
    });
    return () => {
      alive = false;
    };
  }, [url]);

  if (!preview) return null;
  if (!preview.title && !preview.image && !preview.videoUrl && !preview.embedUrl) return null;
  return <PreviewBody preview={preview} />;
}

// Big video sites whose players break inside a sandboxed iframe (Dailymotion, Vimeo, ...).
// Unknown embeds stay sandboxed to block popups and ad redirects.
const TRUSTED_PLAYERS = ["youtube.com", "youtube-nocookie.com", "dailymotion.com", "player.vimeo.com", "streamable.com"];

function isTrustedPlayer(embedUrl: string): boolean {
  try {
    const host = new URL(embedUrl).hostname.toLowerCase();
    return TRUSTED_PLAYERS.some((h) => host === h || host.endsWith("." + h));
  } catch {
    return false;
  }
}

function PreviewBody({ preview }: { preview: LinkPreview }) {
  const { t, blurSensitive } = usePrefs();
  const [revealed, setRevealed] = useState(false);
  const [playing, setPlaying] = useState(false);
  const hidden = preview.sensitive && blurSensitive && !revealed;
  const ratio = preview.width && preview.height ? `${preview.width} / ${preview.height}` : "16 / 9";

  let media = null;
  if (preview.videoUrl) {
    // Direct file: our own player, so the source site's page (and its ads) never loads.
    media = (
      <video
        className="preview-media"
        src={preview.videoUrl}
        poster={preview.image ?? undefined}
        controls
        playsInline
        preload="none"
        style={{ aspectRatio: ratio }}
      />
    );
  } else if (preview.embedUrl && playing) {
    media = (
      <iframe
        className="preview-media"
        src={preview.embedUrl}
        title={preview.title ?? preview.siteName ?? "player"}
        // No popups or top-navigation: blocks most ad redirects from third-party players.
        sandbox={isTrustedPlayer(preview.embedUrl) ? undefined : "allow-scripts allow-same-origin allow-presentation"}
        allow="fullscreen; autoplay; picture-in-picture; encrypted-media"
        allowFullScreen
        // YouTube refuses to play embeds that carry no Referer (error 153).
        referrerPolicy="strict-origin-when-cross-origin"
        loading="lazy"
        style={{ aspectRatio: ratio }}
      />
    );
  } else if (preview.embedUrl) {
    media = (
      <button className="preview-media preview-play" style={{ aspectRatio: ratio }} onClick={() => setPlaying(true)}>
        {preview.image && <img src={preview.image} alt="" loading="lazy" referrerPolicy="no-referrer" />}
        <span className="play-badge" aria-label={t("playVideo")}>▶</span>
      </button>
    );
  } else if (preview.image) {
    media = <img className="preview-media" src={preview.image} alt="" loading="lazy" referrerPolicy="no-referrer" />;
  }

  return (
    <div className="link-preview">
      {media && (
        <div className={`preview-frame${hidden ? " blurred" : ""}`}>
          {media}
          {hidden && (
            <div className="preview-cover">
              <span>{t("sensitiveContent")}</span>
              <button className="chip active" onClick={() => setRevealed(true)}>{t("reveal")}</button>
            </div>
          )}
        </div>
      )}
      <a className="preview-text" href={preview.url} target="_blank" rel="noopener noreferrer">
        {preview.siteName && <span className="preview-site" dir="auto">{preview.siteName}</span>}
        {preview.title && !hidden && <strong dir="auto">{preview.title}</strong>}
        {preview.description && !hidden && <span className="preview-desc" dir="auto">{preview.description}</span>}
        {hidden && <strong>{t("sensitiveContent")}</strong>}
      </a>
    </div>
  );
}
