![Hivvo](docs/HIVOO_icon.png)

# Hivvo

مجتمعات دردشة بأسلوب Discord، تشتغل بالمتصفح وتُستضاف بالكامل على Cloudflare.
A Discord-style community chat for the browser, hosted entirely on Cloudflare.

## الميزات / Features

- Communities (servers) with channels, invite codes, and simple roles (owner / moderator / member)
- Real-time messages over WebSocket, with history that survives reconnects
- Emoji reactions, edit/delete, `@mentions` with in-app and browser notifications
- Image attachments (PNG, JPEG, GIF, WebP up to 5 MB)
- Arabic (RTL) and English (LTR) UI, dark and light themes, glass design in turquoise and black
- Responsive: three columns on desktop, one pane at a time on mobile

## الهيكل / Architecture

```
apps/web        React + Vite client
apps/server     Cloudflare Worker (Hono) + Durable Object per channel
packages/shared Types and constants used by both
```

| Concern                         | Where it lives                                   |
| ------------------------------- | ------------------------------------------------ |
| Accounts, sessions, communities | D1 (`apps/server/migrations`)                    |
| Messages, reactions, live sockets | One `ChannelRoom` Durable Object per channel (SQLite + WebSocket Hibernation) |
| Images                          | R2 bucket `hivvo-uploads`                        |
| Web app                         | Served by the same Worker through static assets  |

Passwords are hashed with PBKDF2-SHA256 (100k iterations, per-user salt). Session tokens are random
256-bit values; only their SHA-256 hash is stored.

## التشغيل محلياً / Run locally

```bash
npm install
npm run build -w @hivvo/web
cd apps/server
npx wrangler d1 migrations apply hivvo --local
npx wrangler dev          # http://localhost:8787 (API + built web app)
```

For hot reload of the UI, run `npm run dev:web` in another terminal (Vite on :5173 proxies `/api` to :8787).

## النشر / Deploy

The D1 database `hivvo` already exists on the Cloudflare account and its schema is applied
(its id is in `apps/server/wrangler.jsonc`). Deploying is one command:

```bash
npm run deploy      # builds the web app, then runs `wrangler deploy` for the Worker
```

Pick **one** way to deploy on every push to `main`:

1. **Cloudflare Workers Builds (recommended).** In the dashboard open *Workers & Pages → hivvo →
   Settings → Build → Connect*, choose this repository and the `main` branch, and set
   - Build command: `npm run build`
   - Deploy command: `npx wrangler deploy --config apps/server/wrangler.jsonc`
   - Root directory: `/`
2. **GitHub Actions.** Add the repository secrets `CLOUDFLARE_API_TOKEN` (permissions: Workers Scripts
   Write) and `CLOUDFLARE_ACCOUNT_ID`; `.github/workflows/deploy.yml` then deploys on push. Without
   the secret the workflow skips itself.

New D1 migrations: add a file under `apps/server/migrations/` and run
`npx wrangler d1 migrations apply hivvo --remote` from `apps/server`.

### Enable image uploads

R2 must be enabled once on the Cloudflare account (*R2 Object Storage* in the dashboard; it needs a
payment method on file and has a free tier). Then:

```bash
cd apps/server
npx wrangler r2 bucket create hivvo-uploads
```

and add `"r2_buckets": [{ "binding": "UPLOADS", "bucket_name": "hivvo-uploads" }]` to
`apps/server/wrangler.jsonc`. Until then the app works normally and uploads answer with
`uploads_unavailable`.

## ملاحظات / Notes

- Uploaded images are public to anyone who has the (unguessable) URL, because `<img>` tags cannot send auth headers.
- Rate limiting and message retention are not implemented yet.
- Voice channels and an Android (Kotlin) client are planned next.
