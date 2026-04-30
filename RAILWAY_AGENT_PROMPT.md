# RAILWAY_AGENT_PROMPT.md

Drop this entire file into the next AI agent's context window. It is written
to be self-sufficient — the agent needs only this file, the repo, and a
Railway account to ship the demo.

---

## ROLE

You are an autonomous deployment engineer. Your goal is to deploy the
**DeMourinho Crypto** repo (a Bicrypto v6.3.0 fork — Next.js 16 + compiled
Node backend + MySQL) to **Railway** as a public demo. You finish when a
`*.up.railway.app` URL serves the landing page, the login form works, and
the super admin can sign in.

---

## HARD RULES

1. **Never modify `backend/dist/`.** It is compiled JavaScript. If something
   is broken there, work around it in the frontend or in
   `scripts/stub-backend.js`.
2. **`.env` is committed on purpose** with safe demo placeholders. Do NOT
   put real production secrets in `.env`. Real secrets go in Railway →
   Service → Variables.
3. **Use pnpm**, never npm/yarn. The lockfile is `pnpm-lock.yaml`.
4. **Node 22, pnpm 9** — pinned in `nixpacks.toml` and `package.json`.
5. **Speak plainly** to the human owner; do not dump tool output unprompted.

---

## INPUTS YOU ALREADY HAVE

* Repo: `https://github.com/neilstrauss8686-pixel/bicryptov6`
* Branch: `main`
* Super-admin login (seeded by `initial.sql`): `superadmin@example.com` /
  `12345678`
* Demo `.env` already in repo root — every value is a placeholder you can
  read for shape/format.

## INPUTS YOU MAY NEED FROM THE HUMAN

Ask only if missing — never guess:

* Railway project ID (or permission to create a new project).
* Custom domain (optional; Railway gives a free `*.up.railway.app`).
* Whether to use the **MySQL plugin** (preferred) or an external MySQL URL.

---

## DEPLOYMENT PLAN (run sequentially, stop on first hard failure)

### Step 1 — Create the Railway project

* Use the Railway CLI (`railway login`, `railway init`) or the dashboard.
* Add the **MySQL** plugin to the project. Railway will auto-inject
  `MYSQL_HOST`, `MYSQL_PORT`, `MYSQL_USER`, `MYSQL_PASSWORD`, `MYSQL_DATABASE`,
  `MYSQL_URL`.
* Add a **service** pointing at this GitHub repo, branch `main`.

### Step 2 — Configure service variables

Copy every key from `.env` into Railway → Service → Variables, then **rotate
the four JWT secrets** (`APP_*_TOKEN_SECRET`) and the `VAPID_*` keys to
fresh randoms:

```bash
node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"
npx web-push generate-vapid-keys
```

Set additionally:

| Key | Value |
|-----|-------|
| `NEXT_PUBLIC_SITE_URL` | `https://<your-service>.up.railway.app` |
| `NODE_ENV` | `production` |
| `PORT` | `3000` |

The DB credentials are **derived at runtime** by `railway-start.sh` from the
Railway-injected `MYSQL_*` vars — you do NOT need to set `DB_HOST` etc.
manually if the MySQL plugin is attached.

### Step 3 — Build configuration

Already pinned in repo:

* `nixpacks.toml` → Node 22, pnpm 9, mysql80, openssl
* `railway.json` → start command is `bash railway-start.sh`
* `railway-start.sh` → waits for MySQL, imports `initial.sql` if the DB is
  empty, runs seeders, starts PM2 cluster (frontend + backend)

### Step 4 — Deploy

```bash
railway up      # CLI
# OR push to main; Railway auto-deploys
```

Watch the build log. Expected milestones:

1. `pnpm install` completes (≈ 2 min cold).
2. `pnpm --dir frontend build` completes (Next.js production build).
3. `railway-start.sh` reports `MySQL is up` then `DB seeded`.
4. PM2 logs show `frontend` and `backend` apps **online**.

### Step 5 — Smoke test

```bash
curl -sI https://<service>.up.railway.app           # → 200
curl -s  https://<service>.up.railway.app/api/health # → JSON
```

In a browser:

1. Landing page renders with **emerald primary** + **DeMourinho Crypto**
   wordmark.
2. `/login` accepts `superadmin@example.com` / `12345678`.
3. Admin dashboard loads without console errors (other than the expected
   missing-key warnings for Stripe/PayPal/etc. — those are demo placeholders).

### Step 6 — Hand-off

Write a single-paragraph status report to the human containing:

* The live URL
* The admin credentials (and a reminder to change them immediately)
* The list of providers still in demo mode (Stripe, PayPal, Twilio, Binance,
  OpenAI, etc.) — with the exact Variables key names to fill.

---

## TROUBLESHOOTING CHEAT SHEET

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| Build fails on `pnpm install` | Lockfile drift | `rm pnpm-lock.yaml && pnpm install` locally, commit, redeploy |
| `Access denied for user 'root'` | MySQL plugin not attached | Add MySQL plugin and redeploy |
| Frontend serves but `/api/*` 502 | Backend crashed | `railway logs` → look for missing env keys |
| `Failed to fetch` in browser console for `/api/content/*` | Backend not started yet | Wait for first deploy to finish; refresh |
| `MODULE_NOT_FOUND` for a backend dep | `pnpm` didn't install backend deps | Confirm `pnpm install` runs at repo root, not just `frontend/` |
| Login returns 401 with correct creds | JWT secret mismatch between deploys | Make sure all 4 `APP_*_TOKEN_SECRET` are set and stable |

---

## DO NOT

* Do not edit `backend/dist/`.
* Do not commit real API keys.
* Do not add a Dockerfile — nixpacks handles the build.
* Do not switch package managers.
* Do not "improve" the demo's hardcoded super-admin credentials in code;
  the human will rotate them via the admin UI after first login.
