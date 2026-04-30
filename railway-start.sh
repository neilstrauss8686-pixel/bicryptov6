#!/usr/bin/env bash
# ============================================================================
# Bicrypto Railway Start Script
# ----------------------------------------------------------------------------
# What this does on every deploy:
#   1. Maps Railway's MYSQL* env vars onto the DB_* vars Bicrypto expects
#   2. Waits for MySQL to be reachable (up to 60s)
#   3. If the database is empty, imports initial.sql (creates all tables)
#   4. Runs Sequelize seeders (creates super admin, default settings, etc.)
#   5. Starts backend (port 4000) and frontend (port 3000) under PM2
#
# Idempotent: re-running on a populated DB is safe; import + seed are skipped.
# ============================================================================
set -e

echo "================================================================"
echo "  Bicrypto Railway Boot"
echo "================================================================"

# -------- Map Railway MySQL plugin vars to Bicrypto's DB_* names ----------
# Railway's MySQL plugin exposes: MYSQLHOST, MYSQLPORT, MYSQLUSER,
# MYSQLPASSWORD, MYSQLDATABASE (and a MYSQL_URL).
export DB_HOST="${DB_HOST:-${MYSQLHOST:-127.0.0.1}}"
export DB_PORT="${DB_PORT:-${MYSQLPORT:-3306}}"
export DB_USER="${DB_USER:-${MYSQLUSER:-root}}"
export DB_PASSWORD="${DB_PASSWORD:-${MYSQLPASSWORD:-}}"
export DB_NAME="${DB_NAME:-${MYSQLDATABASE:-railway}}"

echo "DB target: ${DB_USER}@${DB_HOST}:${DB_PORT}/${DB_NAME}"

# Build a runtime .env so backend/config.js + frontend pick everything up.
# Railway already injects every variable into the process env, but Bicrypto's
# config.js explicitly looks for a .env file, so we synthesize one.
ENV_FILE="$(pwd)/.env"
if [ ! -f "$ENV_FILE" ]; then
  echo "Creating runtime .env from environment..."
  : > "$ENV_FILE"
  # Dump every env var that Bicrypto cares about; quote values safely.
  for v in $(env | awk -F= '{print $1}' | grep -E '^(DB_|NEXT_PUBLIC_|APP_|JWT_|RATE_LIMIT|REDIS_|SMTP_|SENDGRID_|GOOGLE_|FACEBOOK_|STRIPE_|PAYPAL_|COINMARKETCAP_|OPENEXCHANGERATES_|VAPID_|NODE_ENV|PORT)'); do
    val="${!v}"
    # escape any embedded "
    val_esc="${val//\"/\\\"}"
    printf '%s="%s"\n' "$v" "$val_esc" >> "$ENV_FILE"
  done
fi
cp -f "$ENV_FILE" backend/.env || true
cp -f "$ENV_FILE" frontend/.env || true

# -------- Wait for MySQL --------
echo "Waiting for MySQL at ${DB_HOST}:${DB_PORT}..."
ATTEMPTS=0
until node -e "
  const mysql = require('mysql2/promise');
  mysql.createConnection({
    host: process.env.DB_HOST, port: +process.env.DB_PORT,
    user: process.env.DB_USER, password: process.env.DB_PASSWORD
  }).then(c => c.end()).then(() => process.exit(0)).catch(() => process.exit(1));
" 2>/dev/null; do
  ATTEMPTS=$((ATTEMPTS+1))
  if [ "$ATTEMPTS" -gt 30 ]; then
    echo "ERROR: MySQL not reachable after 60s. Check that the MySQL plugin is attached." >&2
    exit 1
  fi
  sleep 2
done
echo "MySQL is reachable."

# -------- Ensure database exists --------
node -e "
  const mysql = require('mysql2/promise');
  (async () => {
    const c = await mysql.createConnection({
      host: process.env.DB_HOST, port: +process.env.DB_PORT,
      user: process.env.DB_USER, password: process.env.DB_PASSWORD
    });
    await c.query('CREATE DATABASE IF NOT EXISTS \`' + process.env.DB_NAME + '\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci');
    await c.end();
  })().catch(e => { console.error(e); process.exit(1); });
"

# -------- Detect empty schema and import initial.sql --------
TABLE_COUNT=$(node -e "
  const mysql = require('mysql2/promise');
  (async () => {
    const c = await mysql.createConnection({
      host: process.env.DB_HOST, port: +process.env.DB_PORT,
      user: process.env.DB_USER, password: process.env.DB_PASSWORD,
      database: process.env.DB_NAME
    });
    const [rows] = await c.query('SHOW TABLES');
    console.log(rows.length);
    await c.end();
  })().catch(e => { console.error(e); process.exit(1); });
")

if [ "$TABLE_COUNT" -eq "0" ]; then
  echo "Empty database detected. Importing initial.sql ($(wc -l < initial.sql) lines)..."
  if command -v mysql >/dev/null 2>&1; then
    mysql -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" < initial.sql
  else
    # Fallback: stream through node
    node scripts/import-sql.js initial.sql
  fi
  echo "Schema imported."

  echo "Running seeders..."
  (cd backend && npx sequelize-cli db:seed:all --config ./config.js) || echo "WARN: seeders reported errors; continuing."
else
  echo "Database already has $TABLE_COUNT tables. Skipping import + seed."
fi

# -------- Start the app --------
echo "Starting backend + frontend under PM2..."
exec npx pm2-runtime start production.config.js --env production
