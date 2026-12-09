# Plan: Server GIS Mapping — deploy `GIS-Mapping-` ke VPS Contabo

**Spec**: tidak ada (dibuat dari deskripsi user + analisis repo) · **Epic**: none · **Created**: 2026-12-09 · **Status**: draft
(Setelah disetujui, salin ke `gis-mapping/.planning/plans/server-gis-mapping.md`.)

## Context
User ingin repo https://github.com/asyrafrzki/GIS-Mapping- (React+Vite+Leaflet, Express, PostgreSQL; peta hara tanah N/P/K/Mg Jawa Barat) online di VPS Contabo (Ubuntu 24.04, 8 GB RAM), diakses via **IP (tanpa domain, HTTP dulu)**, runtime **native PM2 + Nginx**, perubahan kode disimpan di **fork GitHub milik user**.

Repo ini **tidak bisa langsung di-deploy**. Temuan dari membaca kode:
1. **Dua backend, sama-sama hardcode port 3001**:
   - `server.js` (root): API layer berbasis file → `/api/layers`, `/api/summary`, `/api/compare`, `/api/layer/:filename/*`, membaca `public/*.json`.
   - `backend/src/server.js`: API Postgres → `/api/auth`, `/api/points`, `/api/reports`, `/api/dashboard`, `/api/analisis-tanah`.
2. **URL `http://localhost:3001` di-hardcode di frontend**: `src/services/api.js:1`, `src/dashboard.jsx:17`, `src/rekomendasi.jsx:12` → browser pengunjung akan memanggil localhost miliknya sendiri.
3. **Tabel `soil_analysis_results` tidak ada di `backend/schema.sql`**, padahal dipakai oleh `analisisTanahController.js` (INSERT 48 kolom, baris 126–155).
4. **File layer peta `JABAR_{NITROGEN,PHOSPHOR,KALIUM,MAGNESIUM}.json` tidak ada di `public/`**. `src/app.jsx:273` mengambil `/${dataKey}_${filePrefix}.json`, dan root `server.js` membacanya dari `public/`. Isinya **sama dengan** `backend/data/geojson/*.geojson` (property `"name": "JABAR_NITROGEN"`, `gridcode`), jadi cukup di-symlink, tidak perlu konversi.
5. Seed admin default `admin@soilmap.local / admin123` (`backend/src/seed/seedAdmin.js`) → password wajib diganti setelah deploy.

## Arsitektur target

```
Browser ──HTTP:80──► Nginx
                      ├─ /                      → /var/www/gis/dist (hasil vite build, SPA)
                      ├─ /JABAR_*.json          → dist (gzip_static, file .gz dibuat saat deploy)
                      ├─ /api/layer, /api/layers,
                      │  /api/summary, /api/compare → 127.0.0.1:3002  (root server.js, PM2 "gis-layer")
                      └─ /api/*                  → 127.0.0.1:3001  (backend/, PM2 "gis-api")
                                                     └─ PostgreSQL 16 (localhost only, db "soilmap")
```
Frontend dan API berada di origin yang sama, jadi API cukup dipanggil dengan path relatif dan tidak ada masalah CORS.

## File Locations (di fork)

| File | Status | Isi |
|------|--------|-----|
| `src/services/api.js` | ubah | `API_BASE = (import.meta.env.VITE_API_URL ?? 'http://localhost:3001') + '/api'` |
| `src/dashboard.jsx`, `src/rekomendasi.jsx` | ubah | `const API = import.meta.env.VITE_API_URL ?? 'http://localhost:3001'` |
| `.env.production` | baru | `VITE_API_URL=` (kosong → path relatif di build produksi; dev tetap localhost) |
| `server.js` (root) | ubah | `const PORT = process.env.PORT \|\| 3001` |
| `backend/schema.sql` | ubah | tambah `CREATE TABLE IF NOT EXISTS soil_analysis_results (...)`: `id SERIAL PK`, `user_id → users ON DELETE CASCADE`, `point_id → field_points ON DELETE CASCADE`, `point_name/lokasi/daerah/n_source..mg_source/admin_note TEXT`, `radius INTEGER`, kolom angka lainnya `DOUBLE PRECISION`, `created_at TIMESTAMP DEFAULT now()`; nama kolom persis seperti INSERT di controller |
| `deploy/ecosystem.config.cjs` | baru | 2 app PM2: `gis-api` (cwd `backend`, `src/server.js`) dan `gis-layer` (cwd root, `server.js`, `PORT=3002`) |
| `deploy/nginx-gis.conf` | baru | server block di atas: `client_max_body_size 10m`, `gzip on` untuk json/js/css, `gzip_static on` untuk `/JABAR_*.json`, `try_files $uri /index.html` |
| `deploy/deploy.sh` | baru | `git pull` → `npm ci` (root+backend) → symlink 4 geojson ke `public/` → `npm run build` → `gzip -k` JABAR_*.json di dist → rsync dist ke `/var/www/gis/dist` → `psql -f backend/schema.sql` → `pm2 reload` |
| `deploy/smoke.sh` | baru | curl check end-to-end (lihat Verifikasi) |

Pemetaan symlink: `public/JABAR_NITROGEN.json → ../backend/data/geojson/nitrogen.geojson`, `PHOSPHOR→fosfor`, `KALIUM→kalium`, `MAGNESIUM→magnesium`. Dibuat oleh deploy.sh dan di-gitignore (`public/JABAR_*.json`), jadi data 150 MB tidak tersimpan dua kali di git.

## Tasks

### Phase 1: Fork & perbaikan kode (lokal, di `D:\27\KITA\Pak Dhimas\09-VPS\gis-mapping`)
| # | Task | Files |
|---|------|-------|
| 1 | User fork repo di GitHub; clone fork ke folder `gis-mapping` (masih kosong) | — |
| 2 | API base dari env + `.env.production` | `src/services/api.js`, `src/dashboard.jsx`, `src/rekomendasi.jsx` (+`.env.production`) |
| 3 | PORT root server dari env | `server.js` |
| 4 | Tambah tabel `soil_analysis_results` | `backend/schema.sql` |
| 5 | Config deploy | `deploy/ecosystem.config.cjs`, `deploy/nginx-gis.conf`, `.gitignore` |
| 6 | Script deploy + smoke | `deploy/deploy.sh`, `deploy/smoke.sh` |
| 7 | Uji lokal: `npm run build` sukses, lalu push ke fork | — |

### Phase 2: Provisioning VPS (sekali saja, via SSH sebagai root, lalu user `gis`)
| # | Task |
|---|------|
| 8 | `apt update && apt upgrade`; buat user `gis` (sudo), pasang SSH key, set `PasswordAuthentication no` |
| 9 | `ufw allow OpenSSH && ufw allow 'Nginx HTTP' && ufw enable` (Postgres tidak dibuka ke luar) |
| 10 | Install Node 22 LTS (NodeSource; Vite 8 butuh ≥20.19), `npm i -g pm2`, `apt install nginx postgresql git` |
| 11 | Postgres: `CREATE USER soilmap WITH PASSWORD '<acak>'; CREATE DATABASE soilmap OWNER soilmap;` |
| 12 | `git clone <fork> /home/gis/gis-mapping`; buat `backend/.env`: `PORT=3001`, `DATABASE_URL=postgresql://soilmap:<pw>@localhost:5432/soilmap`, `JWT_SECRET=$(openssl rand -hex 32)`, `FRONTEND_URL=http://<IP>`; `chmod 600` |
| 13 | Pasang nginx: symlink `deploy/nginx-gis.conf` ke `sites-enabled`, hapus `default`, `nginx -t && systemctl reload nginx` |

### Phase 3: Deploy pertama (depends on 1 & 2)
| # | Task |
|---|------|
| 14 | `bash deploy/deploy.sh` (memuat schema, build, start PM2) |
| 15 | `pm2 save && pm2 startup` agar aplikasi hidup lagi setelah reboot |
| 16 | Ganti password admin: generate hash `node -e "console.log(require('bcryptjs').hashSync('<pw-baru>',10))"` di `backend/`, lalu `UPDATE users SET password_hash='…' WHERE email='admin@soilmap.local'` |
| 17 | `bash deploy/smoke.sh http://<IP>` lalu uji manual di browser |

**Paralel vs sekuensial:** Phase 1 (task 2–6) dan Phase 2 (task 8–11) bisa dikerjakan paralel karena tidak saling bergantung. Task 12–13 butuh fork sudah di-push (task 7). Phase 3 butuh semuanya.

## Verifikasi (`deploy/smoke.sh`, tiap langkah harus 2xx)
1. `GET /` → HTML berisi `<div id="root">`
2. `GET /api/health` → `{"status":"ok"}` (backend Postgres)
3. `GET /api/layer/JABAR_NITROGEN.json/stats` → JSON statistik (layer server + symlink data)
4. `GET /JABAR_NITROGEN.json` dengan `Accept-Encoding: gzip` → header `Content-Encoding: gzip`
5. `POST /api/auth/register`, lalu login → dapat token
6. Dengan token: `POST /api/points` → `GET /api/analisis-tanah/point/:id/context` → `POST /api/analisis-tanah/save` (menguji tabel baru & lookup GeoJSON), lalu `DELETE /api/points/:id` untuk bersih-bersih

Manual di browser `http://<IP>`: login admin, pilih Jawa Barat → layer N/P/K/Mg tampil, dashboard & rekomendasi memuat chart, digitasi titik tersimpan, analisis tanah tersimpan dan tampil di admin. Cek juga `pm2 logs` dan Network tab (tidak ada request ke `localhost`). Reboot VPS sekali → semua tetap hidup.

## Disederhanakan / dilewati
- **HTTPS**: dilewati karena belum ada domain. Token login dikirim tanpa enkripsi; tambahkan dengan `certbot --nginx` begitu domain mengarah ke IP.
- **Cache JSON di root `server.js`**: `readJsonFile` mem-parse file 20–50 MB di setiap request (dashboard memanggil 6 request sekaligus). Dengan RAM 8 GB masih jalan, tetapi lambat. Tambahkan `Map` cache 3 baris jika dashboard terasa lambat.
- **CI/CD auto-deploy, Docker, backup otomatis**: belum dibuat. Tambahkan `pg_dump` via cron begitu ada data nyata.
- **Gate 2**: arsitektur mengikuti struktur repo apa adanya (tidak ada refactor); semua file baru/ubah terdaftar; setiap task ≤3 file; dependensi ditandai; pengujian = smoke script end-to-end (repo tidak punya test sama sekali; jest terpasang tetapi kosong).
