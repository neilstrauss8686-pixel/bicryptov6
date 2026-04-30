# Bicrypto on Replit + Railway

## What this project is

Bicrypto v6.3.0 — a full cryptocurrency exchange platform (frontend +
backend + 160-table MySQL schema). The backend is **shipped as compiled
JavaScript** (no TypeScript source for the `src/` folder); the frontend is
full Next.js source.

Pre-existing layout:

```
backend/             Compiled Node.js API (dist/), Sequelize models,
                     seeders, jest tests. Source for src/ is NOT included.
frontend/            Next.js 16 app (full source). Tailwind + Radix UI.
initial.sql          160-table MySQL schema (clean install).
database_export.sql.gz  Bigger seeded dump (alternative to initial.sql).
production.config.js PM2 process definitions for backend + frontend.
HOW TO INSTALL/      Original VPS install docs (kept for reference).
```

## How we run it

### On Replit (development / preview only)

The backend can't fully run on Replit because Bicrypto needs MySQL and
Replit only hosts PostgreSQL natively. So the Replit setup is:

- **Frontend** runs as the `Frontend` workflow on port **5000** (Next.js
  dev server, `pnpm exec next dev`). Visible in the preview iframe.
- **Stub backend** (`scripts/stub-backend.js`) runs on port 4000 in the
  same workflow process. It returns minimal JSON responses to keep the
  frontend from spamming connection-refused errors. It is NOT a real
  backend — login, real data, trading, etc. won't work on Replit.

The frontend renders a "Loading" spinner on the home page because the home
view waits for real backend data. This is expected on Replit; the full
experience lives on Railway.

Useful for: **editing code, restyling the UI, hot-reloading components**.

### On Railway (the actual demo target)

See [`RAILWAY_DEPLOY.md`](./RAILWAY_DEPLOY.md) for the full guide.
Summary:

1. Push the repo to GitHub.
2. Railway → New Project from GitHub → adds the Bicrypto service.
3. Add the **MySQL plugin** in the same project.
4. Set env vars (raw editor block in `RAILWAY_DEPLOY.md` § 4).
5. `railway-start.sh` boots the container, waits for MySQL, imports
   `initial.sql` if the DB is empty, runs seeders, then starts both
   processes under PM2.
6. Generate a public domain in **Settings → Networking**.
7. Login with `superadmin@example.com` / `12345678`, change password.

Build files used by Railway:
- `railway.json`     — build/start config.
- `nixpacks.toml`    — Node 22 + pnpm + MySQL client.
- `railway-start.sh` — boot + DB bootstrap + PM2.
- `scripts/import-sql.js` — Node fallback for importing `initial.sql`
  when the `mysql` CLI isn't available.

## What works without extra credentials

After a clean Railway deploy with just the variables from § 4 of the
deploy doc:

- Login / signup / 2FA UI
- Admin panel (super admin auto-seeded)
- Public market data (live BTC/ETH prices, candles, depth) via Binance
  public API through `ccxt` — no API key needed
- Trading UI with moving charts
- Wallet UI (balances 0 — no chain RPCs)
- Multi-language (12 languages), dark/light theming

What needs your own keys later:
- Real fiat (Stripe/PayPal/Paystack)
- Crypto deposits/withdrawals (blockchain RPCs)
- Email (SMTP/SendGrid)
- SMS/OTP (Twilio)
- AI (OpenAI/Gemini/DeepSeek)
- Push (Firebase/VAPID)

## User preferences

- Wants a working Railway demo to unlock VPS funding.
- Replit is the editor / preview surface; Railway is the live demo.
- Plain-language explanations over technical jargon.

## Recent changes (agent log)

- 2026-04-30: Initial setup. Removed 110MB `zipFile.zip`, Windows Node
  binary, and stray sql files. Installed Node 22 + pnpm. Configured
  `Frontend` workflow on port 5000. Added stub backend on port 4000.
  Patched `frontend/next.config.js` to allow `*.replit.dev` and
  `*.up.railway.app` host origins. Wrote `railway.json`,
  `nixpacks.toml`, `railway-start.sh`, `scripts/import-sql.js`,
  `scripts/replit-dev-env.js`, `scripts/stub-backend.js`, and
  `RAILWAY_DEPLOY.md`.

## Compiled-backend caveat

The `backend/dist/` folder is the only backend that exists. We do **not**
edit compiled JS by hand (it's effectively output, not source). All
"backend changes" must happen via env vars or by replacing `dist/`
wholesale with a new build from the original vendor.
