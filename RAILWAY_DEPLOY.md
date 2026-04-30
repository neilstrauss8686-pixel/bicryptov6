# Bicrypto on Railway — Deployment Guide

A practical, copy-paste guide to get a working Bicrypto demo running on
[Railway](https://railway.app). Everything here has been pre-wired in this
repo — `railway.json`, `nixpacks.toml`, `railway-start.sh`, and
`scripts/import-sql.js`.

---

## TL;DR (5-minute path)

1. Push this repo to GitHub.
2. New Railway project → **Deploy from GitHub repo** → pick this repo.
3. In the same project, click **+ New** → **Database** → **Add MySQL**.
4. Open your **service** (the Bicrypto one, not the DB) → **Variables** tab →
   click **Raw Editor** and paste the block from
   [§ 4 Required environment variables](#4-required-environment-variables).
5. Click **Deploy**. First deploy takes ~10 minutes (install + frontend build +
   schema import + seeders).
6. In **Settings → Networking**, click **Generate Domain**. Open it.
7. Login with the seeded super admin (see [§ 7 First login](#7-first-login)).

That's it. The rest of this doc explains *why* each step exists and how to
extend the deployment.

---

## 1. What gets deployed

A single Railway service running both the frontend and backend in one
container, managed by PM2:

| Process  | Port   | What it is                                     |
|----------|--------|------------------------------------------------|
| frontend | 3000   | Next.js app (the UI users see)                 |
| backend  | 4000   | Node.js/TypeScript API (compiled, in `dist/`)  |

Railway's **edge proxy** publishes port 3000 (the frontend) at your
`*.up.railway.app` URL. The frontend talks to the backend at `localhost:4000`
inside the container — nothing else needs to be exposed.

A separate **MySQL plugin** (also a service in the same Railway project)
holds the database. The two services discover each other via Railway's
internal DNS — you don't manage IP addresses.

---

## 2. Files you DO need to upload (push to GitHub)

Push the **entire repo as it is now** to GitHub. The important pieces
Railway will use:

```
railway.json              ← tells Railway how to build & start
nixpacks.toml             ← tells Nixpacks what to install (Node 22, pnpm, MySQL client)
railway-start.sh          ← the boot script (DB wait + import + seed + PM2)
scripts/import-sql.js     ← Node fallback for importing initial.sql
initial.sql               ← the database schema (160 tables, ~4000 lines)
production.config.js      ← PM2 process definitions for backend + frontend
package.json + pnpm-lock.yaml + pnpm-workspace.yaml
backend/                  ← compiled backend (dist/)
frontend/                 ← Next.js source
```

## 2b. Files you do NOT need (and should leave out / are gitignored)

- `node_modules/` — Railway reinstalls fresh
- `.env` — never commit; set vars in the Railway dashboard
- `zipFile.zip`, `database_export.sql.gz` (large dump — only needed if you
  want to import existing seeded data instead of starting clean from
  `initial.sql`; see [§ 6](#6-using-database_exportsqlgz-instead-of-initialsql))
- `node-v22.14.0-win-x64/` — Windows binary, useless on Linux
- `HOW TO INSTALL/` — old VPS docs, not relevant to Railway
- `installer.sh` — VPS installer, not used on Railway

These are already removed or `.gitignore`d.

---

## 3. Step-by-step on Railway

### 3a. Create the project

1. https://railway.app → **New Project** → **Deploy from GitHub repo**
2. Authorize Railway to read your repo, pick the Bicrypto repo.
3. Railway auto-detects `nixpacks.toml` and starts an initial build. **It will
   fail the first time** because the DB isn't attached yet. That's fine.

### 3b. Add MySQL

1. In the same project, click **+ New → Database → Add MySQL**.
2. Wait ~30 seconds for it to provision.
3. Click on the MySQL service → **Variables** tab. You'll see Railway
   auto-generated values like `MYSQLHOST`, `MYSQLPORT`, `MYSQLUSER`,
   `MYSQLPASSWORD`, `MYSQLDATABASE`. **You don't copy these manually** —
   Railway can inject them into the Bicrypto service.

### 3c. Reference MySQL in the Bicrypto service

1. Open the **Bicrypto service** → **Variables** → click **+ New Variable**.
2. For each of the five DB variables, click the small chain-link icon
   ("Reference") and pick the value from the MySQL plugin:

   | Variable       | Reference                        |
   |----------------|----------------------------------|
   | `DB_HOST`      | `${{ MySQL.MYSQLHOST }}`         |
   | `DB_PORT`      | `${{ MySQL.MYSQLPORT }}`         |
   | `DB_USER`      | `${{ MySQL.MYSQLUSER }}`         |
   | `DB_PASSWORD`  | `${{ MySQL.MYSQLPASSWORD }}`     |
   | `DB_NAME`      | `${{ MySQL.MYSQLDATABASE }}`     |

   `railway-start.sh` will also fall back to the raw `MYSQL*` vars if the
   `DB_*` ones aren't set, so technically you can skip this step — but
   setting them explicitly makes it clearer.

### 3d. Set the rest of the variables (see § 4 below)

Use the **Raw Editor** in the Variables tab — it's much faster than adding
one at a time. Paste the block from § 4, save.

### 3e. Generate the domain

**Settings → Networking → Generate Domain**. You'll get something like
`bicrypto-production-1234.up.railway.app`. Copy it — you need it for the
`NEXT_PUBLIC_SITE_URL` variable. Update that variable, then redeploy.

### 3f. Watch the first deploy

In the **Deployments** tab, click the active deploy and watch the logs.
You should see, in order:

```
DB target: <user>@<host>:3306/<dbname>
Waiting for MySQL at ...
MySQL is reachable.
Empty database detected. Importing initial.sql ...
Schema imported.
Running seeders...
Starting backend + frontend under PM2...
[PM2][backend] online
[PM2][frontend] online
✓ Ready in 4.2s
```

Total time: 8–12 minutes for a cold deploy.

---

## 4. Required environment variables

Open Bicrypto service → **Variables → Raw Editor** and paste this
(replace the `CHANGE_ME` values):

```env
# ---------- App ----------
NODE_ENV=production
PORT=3000
NEXT_PUBLIC_SITE_URL=https://CHANGE_ME.up.railway.app
NEXT_PUBLIC_SITE_NAME=Bicrypto
NEXT_PUBLIC_SITE_DESCRIPTION=Bicrypto cryptocurrency exchange platform
NEXT_PUBLIC_DEMO_STATUS=false
NEXT_PUBLIC_FRONTEND_PORT=3000
NEXT_PUBLIC_BACKEND_PORT=4000
NEXT_PUBLIC_BACKEND_THREADS=2
NEXT_PUBLIC_DEFAULT_LANGUAGE=en
NEXT_PUBLIC_LANGUAGES=en,es,fr,de,it,pt,ru,ar,ja,ko,hi,tr
NEXT_PUBLIC_DEFAULT_THEME=dark
NEXT_PUBLIC_FRONTEND=true

# ---------- Database (link to MySQL plugin via References, see § 3c) ----------
DB_HOST=${{ MySQL.MYSQLHOST }}
DB_PORT=${{ MySQL.MYSQLPORT }}
DB_USER=${{ MySQL.MYSQLUSER }}
DB_PASSWORD=${{ MySQL.MYSQLPASSWORD }}
DB_NAME=${{ MySQL.MYSQLDATABASE }}

# ---------- Token secrets — REGENERATE THESE ----------
# Generate each one fresh:
#   node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"
APP_ACCESS_TOKEN_SECRET=CHANGE_ME_128_HEX_CHARS
APP_REFRESH_TOKEN_SECRET=CHANGE_ME_128_HEX_CHARS
APP_RESET_TOKEN_SECRET=CHANGE_ME_128_HEX_CHARS
APP_VERIFY_TOKEN_SECRET=CHANGE_ME_128_HEX_CHARS
JWT_EXPIRY=30m
JWT_REFRESH_EXPIRY=30d
JWT_RESET_EXPIRY=1h

# ---------- Rate limiting ----------
RATE_LIMIT=100
RATE_LIMIT_EXPIRY=60
APP_CLIENT_PLATFORM=browser

# ---------- Public market data exchange (no API keys needed for read-only) -
# ccxt streams public price feeds & order book from this exchange.
# bin = Binance, kuc = KuCoin, kra = Kraken, okx = OKX, xt = XT
NEXT_PUBLIC_EXCHANGE=bin

# ---------- Email (use 'local' to make backend boot without SMTP) ----------
APP_EMAILER=local
APP_EMAIL_SENDER_NAME=Bicrypto
NEXT_PUBLIC_APP_EMAIL=admin@example.com
APP_SENDMAIL_PATH=/usr/sbin/sendmail

# ---------- Optional placeholders (safe to leave blank for demo) ----------
NEXT_PUBLIC_GOOGLE_CLIENT_ID=
NEXT_PUBLIC_GOOGLE_ANALYTICS_ID=
NEXT_PUBLIC_FACEBOOK_PIXEL_ID=
NEXT_PUBLIC_APP_PAYPAL_CLIENT_ID=
REDIS_HOST=
REDIS_PORT=6379
REDIS_PASSWORD=
```

After saving, Railway redeploys automatically.

---

## 5. What works out of the box (no extra keys)

After a clean deploy, with **only** the variables above set, you get:

- ✅ Login / signup / 2FA UI
- ✅ Admin panel (super admin auto-seeded — see § 7)
- ✅ Public market data: live BTC/ETH/etc. prices, candles, depth charts
  via Binance public API (`ccxt`, no key required)
- ✅ Trading UI with moving charts
- ✅ Wallet UI (balances will be 0 — no chain RPCs configured)
- ✅ User profile, KYC forms, settings
- ✅ Multi-language switching (12 languages)
- ✅ Dark / light theming

What does **not** work without you adding your own credentials:

- ❌ Real fiat deposits/withdrawals (needs Stripe/PayPal/Paystack keys)
- ❌ Real crypto deposits/withdrawals to user wallets (needs blockchain RPCs)
- ❌ Email delivery (signup confirmations, password resets) — needs SMTP
- ❌ SMS / OTP (needs Twilio)
- ❌ AI features (needs OpenAI / Gemini / DeepSeek key)
- ❌ Push notifications (needs Firebase / VAPID)
- ❌ KYC provider integrations
- ❌ Authenticated exchange trades on YOUR behalf (the UI uses public data;
  signed orders need your real Binance/KuCoin API keys)

This is enough for a *demonstration* — investors can see the trading UI,
moving charts, and the admin panel.

---

## 6. Using `database_export.sql.gz` instead of `initial.sql`

`initial.sql` gives you an **empty schema with default settings** —
clean slate. The `database_export.sql.gz` (561 KB) is a richer dump
with sample users / orders / market data already populated.

To use it instead:

1. Decompress and rename:
   ```bash
   gunzip -c database_export.sql.gz > initial.sql
   git add initial.sql && git commit -m "use richer seed dump"
   ```
2. Push and redeploy.

`railway-start.sh` will pick it up the same way (it just imports whatever
`initial.sql` it finds when the database is empty).

---

## 7. First login

The `superAdmin` seeder creates this account:

```
Email:    superadmin@example.com
Password: 12345678
```

**Change the password immediately** after first login (Profile → Security).

If the seeders failed (check the deploy log), run them manually from
Railway → Bicrypto service → ⋮ menu → **Open Shell**:

```bash
cd backend && npx sequelize-cli db:seed:all --config ./config.js
```

---

## 8. Updating the deploy

- **Code change**: just `git push`. Railway auto-deploys on push.
- **New env var**: add it in **Variables**, Railway auto-redeploys.
- **Wipe DB and re-seed**: in MySQL plugin → ⋮ → **Reset**. Next deploy
  re-imports `initial.sql` and re-seeds.

---

## 9. Cost estimate (Railway pricing as of late 2025)

- Bicrypto service: ~$5–15/mo (depending on traffic; ~512MB–1GB RAM idle)
- MySQL plugin: ~$5/mo (1GB)
- Egress: pennies for a demo

Plan on **$15–25/mo** for a comfortable demo. Railway gives every account
$5/mo of free credit on the Hobby plan.

---

## 10. Troubleshooting

**Deploy fails with "MySQL not reachable"**
The MySQL plugin isn't attached, or the variable references in § 3c are
wrong. Open the MySQL service variables and confirm `MYSQLHOST`,
`MYSQLPORT`, etc. exist.

**Frontend builds but backend crashes**
Open the deploy log and search for errors. Most common: a token secret is
missing or shorter than 64 chars.

**Frontend shows "Loading" forever**
The backend isn't responding. In Railway shell: `pm2 logs backend`.
Usually a DB connection issue — check `DB_*` variables.

**Out of memory during build**
Bump the service plan one tier, or reduce `NODE_OPTIONS` in `nixpacks.toml`.

**"Lit is in dev mode" warning**
Cosmetic only. Ignore — happens because some wallet libraries ship dev
builds.

---

## 11. After the demo, before going live

If/when you move to a VPS later:

- Use `installer.sh` from the original repo (it sets up nginx + SSL +
  PM2 + MySQL + Redis on a fresh Ubuntu/Debian box).
- Set `NEXT_PUBLIC_DEMO_STATUS=false`, `APP_CLIENT_PLATFORM=browser`.
- Replace every `CHANGE_ME` token secret.
- Add real SMTP, exchange API keys, blockchain RPCs.
- Enable HTTPS via Let's Encrypt (the installer does this).
