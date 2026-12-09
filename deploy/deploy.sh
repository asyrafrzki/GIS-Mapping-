#!/usr/bin/env bash
# Deploy/update di VPS (sebagai user gis): bash deploy/deploy.sh
set -euo pipefail
cd "$(dirname "$0")/.."
WEB_DIR=/var/www/gis/dist

git pull --ff-only

npm ci
(cd backend && npm ci --omit=dev)

# Layer peta untuk frontend + server.js: isinya sama dengan data backend
declare -A LAYERS=([NITROGEN]=nitrogen [PHOSPHOR]=fosfor [KALIUM]=kalium [MAGNESIUM]=magnesium)
for key in "${!LAYERS[@]}"; do
  ln -sfn "../backend/data/geojson/${LAYERS[$key]}.geojson" "public/JABAR_${key}.json"
done

npm run build
gzip -kf9 dist/JABAR_*.json

mkdir -p "$WEB_DIR"
rsync -aL --delete dist/ "$WEB_DIR/"

# Schema idempotent (CREATE TABLE IF NOT EXISTS)
DATABASE_URL=$(grep -E '^DATABASE_URL=' backend/.env | cut -d= -f2-)
PGOPTIONS="-c client_min_messages=warning" psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -q -f backend/schema.sql

pm2 startOrReload deploy/ecosystem.config.cjs --update-env
pm2 save
echo "Deploy selesai. Cek: bash deploy/smoke.sh http://<IP-VPS>"
