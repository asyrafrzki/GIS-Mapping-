#!/usr/bin/env bash
# Smoke test end-to-end: bash deploy/smoke.sh http://IP-VPS
set -euo pipefail
BASE=${1:?Pemakaian: smoke.sh http://IP-VPS}
c() { curl -fsS --max-time 120 "$@"; }
ok() { echo "OK   $*"; }
json() { sed -nE "s/.*\"$1\":\"?([^\",}]*).*/\1/p"; }

c "$BASE/" | grep -q 'id="root"'                                   && ok "frontend (dist)"
c "$BASE/api/health" | grep -q '"ok"'                               && ok "gis-api + Postgres"
c "$BASE/api/layer/JABAR_NITROGEN.json/stats" | grep -q '{'         && ok "gis-layer + data symlink"
c -I -H 'Accept-Encoding: gzip' "$BASE/JABAR_NITROGEN.json" | grep -qi 'content-encoding: gzip' && ok "GeoJSON gzip_static"

EMAIL="smoke$(date +%s)@test.local"
TOKEN=$(c -X POST "$BASE/api/auth/register" -H 'Content-Type: application/json' \
  -d "{\"name\":\"Smoke\",\"email\":\"$EMAIL\",\"password\":\"smoke12345\"}" | json token)
[ -n "$TOKEN" ] && ok "register -> token"
AUTH=(-H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json')

POINT_ID=$(c -X POST "$BASE/api/points" "${AUTH[@]}" -d '{"jenis":"sampel","nama":"Smoke","tanggal":"2026-01-01",
  "lokasi":"Bogor","daerah":"Jawa Barat","lat":-6.4087,"lng":106.5551,"radius":50}' | json id)
[ -n "$POINT_ID" ] && ok "buat titik #$POINT_ID"

c "$BASE/api/analisis-tanah/point/$POINT_ID/context" "${AUTH[@]}" | grep -q '{' && ok "konteks hara GeoJSON"
c -X POST "$BASE/api/analisis-tanah/save" "${AUTH[@]}" \
  -d "{\"pointId\":$POINT_ID,\"umur\":5,\"luas\":1,\"protas\":20,\"jumlahPohon\":130}" | grep -q '"id"' && ok "simpan analisis (tabel soil_analysis_results)"
c -X DELETE "$BASE/api/points/$POINT_ID" "${AUTH[@]}" >/dev/null   && ok "hapus titik uji"

echo "Semua cek lulus. (User uji $EMAIL tertinggal di DB; hapus bila perlu.)"
