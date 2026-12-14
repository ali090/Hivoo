import type { LinkPreview } from "@hivvo/shared";

const MAX_BYTES = 512 * 1024;
const MAX_JSON_BYTES = 100 * 1024;
const TIMEOUT_MS = 6000;
const MAX_REDIRECTS = 3;
const USER_AGENT = "Mozilla/5.0 (compatible; HivvoBot/1.0; link preview)";

/** Hosts that are always adult/sensitive, even when the page carries no rating meta tag. */
const SENSITIVE_HOSTS = ["redgifs.com", "pornhub.com", "xvideos.com", "xhamster.com", "xnxx.com"];

const VIDEO_FILE = /\.(mp4|webm|mov|m4v|ogv)(\?|#|$)/i;
const IMAGE_FILE = /\.(png|jpe?g|gif|webp|avif)(\?|#|$)/i;

// ---- URL safety ------------------------------------------------------------

function isPrivateIPv4(host: string): boolean {
  const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (!m) return false;
  const [a, b] = [Number(m[1]), Number(m[2])];
  return (
    a === 0 ||
    a === 10 ||
    a === 127 ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) ||
    (a === 100 && b >= 64 && b <= 127) ||
    a >= 224
  );
}

/** Returns a URL only if it is a plain public http(s) address. */
export function parsePublicUrl(raw: string, allowPrivate = false): URL | null {
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    return null;
  }
  if (url.protocol !== "https:" && url.protocol !== "http:") return null;
  if (url.username || url.password) return null;
  if (allowPrivate) return url;
  if (url.port && url.port !== "80" && url.port !== "443") return null;
  const host = url.hostname.toLowerCase();
  if (host.includes(":") || host.startsWith("[")) return null; // IPv6 literals
  if (isPrivateIPv4(host)) return null;
  if (!host.includes(".")) return null; // "localhost", bare intranet names
  if (/\.(local|localhost|internal|lan|home|corp|intranet)$/.test(host)) return null;
  return url;
}

async function safeFetch(start: URL, accept: string, allowPrivate: boolean): Promise<Response | null> {
  let url = start;
  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
    let response: Response;
    try {
      response = await fetch(url.toString(), {
        redirect: "manual",
        signal: controller.signal,
        headers: { "user-agent": USER_AGENT, accept, "accept-language": "en,ar;q=0.8" },
      });
    } catch {
      return null;
    } finally {
      clearTimeout(timer);
    }
    if (response.status >= 300 && response.status < 400) {
      const location = response.headers.get("location");
      response.body?.cancel().catch(() => {});
      if (!location) return null;
      const next = parsePublicUrl(new URL(location, url).toString(), allowPrivate);
      if (!next) return null;
      url = next;
      continue;
    }
    // Remember the final address for resolving relative links.
    Object.defineProperty(response, "finalUrl", { value: url.toString() });
    return response;
  }
  return null;
}

function finalUrlOf(response: Response, fallback: URL): URL {
  const value = (response as Response & { finalUrl?: string }).finalUrl;
  return value ? new URL(value) : fallback;
}

/** Caps how much of a body we are willing to read. */
function limited(response: Response, maxBytes: number): Response {
  if (!response.body) return response;
  let seen = 0;
  const cap = new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      seen += chunk.byteLength;
      if (seen > maxBytes) {
        controller.terminate();
        return;
      }
      controller.enqueue(chunk);
    },
  });
  return new Response(response.body.pipeThrough(cap), {
    status: response.status,
    headers: response.headers,
  });
}

// ---- parsing ---------------------------------------------------------------

interface Scraped {
  meta: Map<string, string>;
  title: string;
  oembed: string | null;
}

async function scrapeHtml(response: Response): Promise<Scraped> {
  const meta = new Map<string, string>();
  let title = "";
  let oembed: string | null = null;

  const rewriter = new HTMLRewriter()
    .on("meta", {
      element(el) {
        const key = (el.getAttribute("property") ?? el.getAttribute("name") ?? "").toLowerCase();
        const content = el.getAttribute("content");
        if (key && content && !meta.has(key)) meta.set(key, content.trim());
      },
    })
    .on("title", {
      text(chunk) {
        if (title.length < 300) title += chunk.text;
      },
    })
    .on("link", {
      element(el) {
        const type = (el.getAttribute("type") ?? "").toLowerCase();
        const rel = (el.getAttribute("rel") ?? "").toLowerCase();
        const href = el.getAttribute("href");
        if (href && !oembed && rel.includes("alternate") && type === "application/json+oembed") {
          oembed = href;
        }
      },
    });

  await rewriter.transform(limited(response, MAX_BYTES)).arrayBuffer().catch(() => null);
  return { meta, title: title.trim(), oembed };
}

function abs(base: URL, value: string | undefined | null): string | null {
  if (!value) return null;
  try {
    const url = new URL(value, base);
    return url.protocol === "https:" || url.protocol === "http:" ? url.toString() : null;
  } catch {
    return null;
  }
}

function toHttps(value: string | null): string | null {
  if (!value) return null;
  return value.startsWith("http://") ? "https://" + value.slice(7) : value;
}

function num(value: string | undefined): number | null {
  const n = value ? Number.parseInt(value, 10) : NaN;
  return Number.isFinite(n) && n > 0 && n < 10000 ? n : null;
}

function clip(value: string | null | undefined, max: number): string | null {
  const text = value?.replace(/\s+/g, " ").trim();
  return text ? text.slice(0, max) : null;
}

function hostMatches(host: string, list: string[]): boolean {
  return list.some((h) => host === h || host.endsWith("." + h));
}

interface OEmbed {
  title?: string;
  thumbnail_url?: string;
  html?: string;
  provider_name?: string;
  width?: number;
  height?: number;
}

async function fetchOEmbed(endpoint: string, base: URL, allowPrivate: boolean): Promise<OEmbed | null> {
  const url = parsePublicUrl(new URL(endpoint, base).toString(), allowPrivate);
  if (!url) return null;
  const response = await safeFetch(url, "application/json", allowPrivate);
  if (!response || !response.ok) {
    response?.body?.cancel().catch(() => {});
    return null;
  }
  try {
    const text = await limited(response, MAX_JSON_BYTES).text();
    return JSON.parse(text) as OEmbed;
  } catch {
    return null;
  }
}

function iframeSrc(html: string | undefined): string | null {
  if (!html) return null;
  const match = /<iframe\b[^>]*\ssrc=["']([^"']+)["']/i.exec(html);
  if (!match?.[1]) return null;
  const src = match[1].replace(/&amp;/g, "&");
  const url = src.startsWith("//") ? "https:" + src : src;
  return url.startsWith("https://") ? url : null;
}


// ---- well-known video sites --------------------------------------------------
// These are handled without scraping the page: the embed URL is derived from the link itself,
// so previews still work when the site blocks or consent-walls server requests.

interface KnownVideo {
  embedUrl: string;
  image: string | null;
  siteName: string;
  oembed: string;
  width: number;
  height: number;
}

function knownVideo(url: URL): KnownVideo | null {
  const host = url.hostname.toLowerCase().replace(/^(www|m|music)\./, "");
  const path = url.pathname;
  const enc = encodeURIComponent(url.toString());

  // YouTube
  let id: string | null = null;
  let short = false;
  if (host === "youtu.be") id = path.split("/")[1] ?? null;
  else if (host === "youtube.com" || host === "youtube-nocookie.com") {
    if (path === "/watch") id = url.searchParams.get("v");
    else {
      const m = /^\/(shorts|embed|live|v)\/([^/?#]+)/.exec(path);
      if (m) {
        id = m[2] ?? null;
        short = m[1] === "shorts";
      }
    }
  }
  if (id && /^[A-Za-z0-9_-]{11}$/.test(id)) {
    return {
      embedUrl: `https://www.youtube.com/embed/${id}?playsinline=1&rel=0`,
      image: `https://i.ytimg.com/vi/${id}/hqdefault.jpg`,
      siteName: "YouTube",
      oembed: `https://www.youtube.com/oembed?format=json&url=${enc}`,
      width: short ? 9 : 16,
      height: short ? 16 : 9,
    };
  }

  // Dailymotion
  let dm: string | null = null;
  if (host === "dai.ly") dm = path.split("/")[1] ?? null;
  else if (host === "dailymotion.com") dm = /^\/(?:embed\/)?video\/([A-Za-z0-9]+)/.exec(path)?.[1] ?? null;
  if (dm && /^[A-Za-z0-9]{5,12}$/.test(dm)) {
    return {
      embedUrl: `https://www.dailymotion.com/embed/video/${dm}`,
      image: `https://www.dailymotion.com/thumbnail/video/${dm}`,
      siteName: "Dailymotion",
      oembed: `https://www.dailymotion.com/services/oembed?format=json&url=${enc}`,
      width: 16,
      height: 9,
    };
  }

  // Vimeo
  const vimeo = host === "vimeo.com" ? /^\/(\d{5,12})(?:\/|$)/.exec(path)?.[1] : null;
  if (vimeo) {
    return {
      embedUrl: `https://player.vimeo.com/video/${vimeo}`,
      image: null,
      siteName: "Vimeo",
      oembed: `https://vimeo.com/api/oembed.json?url=${enc}`,
      width: 16,
      height: 9,
    };
  }

  // Streamable
  const streamable = host === "streamable.com" ? /^\/(?:e\/)?([a-z0-9]{4,10})$/.exec(path)?.[1] : null;
  if (streamable) {
    return {
      embedUrl: `https://streamable.com/e/${streamable}`,
      image: null,
      siteName: "Streamable",
      oembed: `https://api.streamable.com/oembed.json?url=${enc}`,
      width: 16,
      height: 9,
    };
  }
  return null;
}

/**
 * RedGifs pages only expose a small silent clip in their meta tags. Their public API
 * returns the full HD file (with sound, when the clip has any).
 */
async function redgifsVideo(page: URL): Promise<{ url: string; width: number | null; height: number | null } | null> {
  const match = page.pathname.match(/^\/(?:watch|ifr)\/([a-z0-9]+)/i);
  if (!match) return null;
  try {
    const auth = await fetch("https://api.redgifs.com/v2/auth/temporary", { signal: AbortSignal.timeout(5000) });
    if (!auth.ok) {
      console.error("redgifs auth failed", auth.status);
      return null;
    }
    const { token } = (await auth.json()) as { token?: string };
    if (!token) return null;
    const res = await fetch(`https://api.redgifs.com/v2/gifs/${match[1]!.toLowerCase()}`, {
      headers: { authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(5000),
    });
    if (!res.ok) {
      console.error("redgifs gif failed", res.status);
      return null;
    }
    const body = (await res.json()) as { gif?: { urls?: { hd?: string; sd?: string }; width?: number; height?: number } };
    const url = toHttps(body.gif?.urls?.hd ?? body.gif?.urls?.sd ?? null);
    if (!url || !hostMatches(new URL(url).hostname.toLowerCase(), ["redgifs.com"])) return null;
    return { url, width: body.gif?.width ?? null, height: body.gif?.height ?? null };
  } catch (e) {
    console.error("redgifs resolve failed", e);
    return null;
  }
}

/**
 * Fallback when the RedGifs API is unavailable: the page meta points at "Name-silent.mp4"; the full
 * file with sound (if the clip has any) is "Name.mp4" on the same host. Used only if it really exists.
 */
async function redgifsFullFile(silentUrl: string): Promise<string | null> {
  if (!/-(silent|mobile)\.mp4$/i.test(silentUrl)) return null;
  const full = silentUrl.replace(/-(silent|mobile)\.mp4$/i, ".mp4");
  try {
    const res = await fetch(full, {
      headers: { range: "bytes=0-0", referer: "https://www.redgifs.com/" },
      signal: AbortSignal.timeout(4000),
    });
    res.body?.cancel().catch(() => {});
    const type = (res.headers.get("content-type") ?? "").toLowerCase();
    if ((res.status === 200 || res.status === 206) && type.startsWith("video/")) return full;
  } catch (e) {
    console.error("redgifs full-file check failed", e);
  }
  return null;
}

export interface PreviewOptions {
  /** Tests only: allow localhost targets. */
  allowPrivate?: boolean;
}

/** Builds a preview for a public URL, or null if the page cannot be read. */
export async function buildPreview(rawUrl: string, options: PreviewOptions = {}): Promise<LinkPreview | null> {
  const allowPrivate = options.allowPrivate === true;
  const start = parsePublicUrl(rawUrl, allowPrivate);
  if (!start) return null;

  const known = knownVideo(start);
  if (known) {
    const oe = await fetchOEmbed(known.oembed, start, allowPrivate);
    return {
      url: start.toString(),
      title: clip(oe?.title, 200),
      description: clip((oe as { author_name?: string } | null)?.author_name, 400),
      image: toHttps(abs(start, oe?.thumbnail_url ?? known.image)),
      siteName: known.siteName,
      videoUrl: null,
      embedUrl: known.embedUrl,
      width: known.width,
      height: known.height,
      sensitive: false,
    };
  }

  const response = await safeFetch(start, "text/html,application/xhtml+xml,video/*,image/*;q=0.8", allowPrivate);
  if (!response || !response.ok) {
    response?.body?.cancel().catch(() => {});
    return null;
  }
  const page = finalUrlOf(response, start);
  const host = page.hostname.toLowerCase();
  const contentType = (response.headers.get("content-type") ?? "").split(";")[0]!.trim().toLowerCase();

  const base: LinkPreview = {
    url: page.toString(),
    title: null,
    description: null,
    image: null,
    siteName: null,
    videoUrl: null,
    embedUrl: null,
    width: null,
    height: null,
    sensitive: hostMatches(host, SENSITIVE_HOSTS),
  };

  // The link itself is a media file.
  if (contentType.startsWith("video/") || VIDEO_FILE.test(page.pathname)) {
    response.body?.cancel().catch(() => {});
    return { ...base, videoUrl: page.toString(), title: decodeURIComponent(page.pathname.split("/").pop() ?? "") || null };
  }
  if (contentType.startsWith("image/") || IMAGE_FILE.test(page.pathname)) {
    response.body?.cancel().catch(() => {});
    return { ...base, image: page.toString() };
  }
  if (contentType !== "text/html" && contentType !== "application/xhtml+xml") {
    response.body?.cancel().catch(() => {});
    return null;
  }

  const { meta, title, oembed } = await scrapeHtml(response);
  const get = (...keys: string[]) => keys.map((k) => meta.get(k)).find((v) => !!v);

  // 1. Direct video file (best: native player, no third-party page, no ads).
  let videoUrl: string | null = null;
  let embedUrl: string | null = null;
  const ogVideo = abs(page, get("og:video:secure_url", "og:video:url", "og:video"));
  const ogVideoType = (get("og:video:type") ?? "").toLowerCase();
  const stream = abs(page, get("twitter:player:stream"));
  for (const candidate of [ogVideo, stream]) {
    if (!candidate) continue;
    const isFile = ogVideoType.startsWith("video/") || VIDEO_FILE.test(new URL(candidate).pathname);
    if (isFile && !/mpegurl/i.test(ogVideoType) && !candidate.includes(".m3u8")) {
      videoUrl = toHttps(candidate);
      break;
    }
    if (candidate === ogVideo && ogVideoType.includes("html")) embedUrl = toHttps(candidate);
  }

  // 2. Embedded player: oEmbed iframe, twitter:player, or og:video pointing to a page.
  let oe: OEmbed | null = null;
  if (oembed) oe = await fetchOEmbed(oembed, page, allowPrivate);
  if (!videoUrl && !embedUrl) {
    embedUrl =
      iframeSrc(oe?.html) ??
      toHttps(abs(page, get("twitter:player"))) ??
      (ogVideo && !VIDEO_FILE.test(new URL(ogVideo).pathname) ? toHttps(ogVideo) : null);
    if (embedUrl && !embedUrl.startsWith("https://")) embedUrl = null;
  }

  let resolvedW: number | null = null;
  let resolvedH: number | null = null;
  if (hostMatches(host, ["redgifs.com"])) {
    const full = await redgifsVideo(page);
    if (full) {
      videoUrl = full.url;
      embedUrl = null;
      resolvedW = full.width;
      resolvedH = full.height;
    } else if (videoUrl) {
      videoUrl = (await redgifsFullFile(videoUrl)) ?? videoUrl;
    }
  }

  const rating = (get("rating") ?? "").toLowerCase();
  const adult =
    rating === "adult" ||
    rating === "mature" ||
    rating.startsWith("rta-5042") ||
    get("rta-label") !== undefined ||
    (get("og:restrictions:age") ?? "").startsWith("18");

  return {
    ...base,
    title: clip(get("og:title", "twitter:title") ?? oe?.title ?? title, 200),
    description: clip(get("og:description", "twitter:description", "description"), 400),
    image: toHttps(abs(page, get("og:image:secure_url", "og:image", "twitter:image", "twitter:image:src") ?? oe?.thumbnail_url)),
    siteName: clip(get("og:site_name") ?? oe?.provider_name ?? host.replace(/^www\./, ""), 80),
    videoUrl,
    embedUrl,
    width: resolvedW ?? num(get("og:video:width", "twitter:player:width")) ?? (oe?.width ?? null),
    height: resolvedH ?? num(get("og:video:height", "twitter:player:height")) ?? (oe?.height ?? null),
    sensitive: base.sensitive || adult,
  };
}
