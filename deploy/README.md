# Deploy ke VPS (Ubuntu 24.04, akses via IP)

Arsitektur: Nginx :80 → `dist/` (frontend), `/api/layer|layers|summary|compare` → `gis-layer` :3002 (root `server.js`), `/api/*` lainnya → `gis-api` :3001 (`backend/`) → PostgreSQL lokal.

## 1. Provisioning (sekali, sebagai root)

```bash
apt update && apt upgrade -y
apt install -y nginx postgresql git rsync
curl -fsSL https://deb.nodesource.com/setup_22.x | bash - && apt install -y nodejs
npm i -g pm2

adduser gis && usermod -aG sudo gis
mkdir -p /home/gis/.ssh && cp ~/.ssh/authorized_keys /home/gis/.ssh/ && chown -R gis: /home/gis/.ssh
# Pastikan bisa login `ssh gis@IP` dengan key dulu, BARU matikan login password:
sed -i 's/^#\?PasswordAuthentication .*/PasswordAuthentication no/' /etc/ssh/sshd_config && systemctl reload ssh

ufw allow OpenSSH && ufw allow 'Nginx HTTP' && ufw --force enable

PW=$(openssl rand -hex 24); echo "DB password: $PW"   # simpan
sudo -u postgres psql -c "CREATE USER soilmap WITH PASSWORD '$PW';" -c "CREATE DATABASE soilmap OWNER soilmap;"

mkdir -p /var/www/gis && chown gis: /var/www/gis
```

## 2. Kode & env (sebagai user `gis`)

```bash
git clone https://github.com/<akun-anda>/GIS-Mapping-.git ~/gis-mapping && cd ~/gis-mapping
cat > backend/.env <<EOF
PORT=3001
DATABASE_URL=postgresql://soilmap:<DB-PASSWORD>@localhost:5432/soilmap
JWT_SECRET=$(openssl rand -hex 32)
FRONTEND_URL=http://<IP-VPS>
EOF
chmod 600 backend/.env
```

## 3. Nginx (sebagai root)

```bash
ln -s /home/gis/gis-mapping/deploy/nginx-gis.conf /etc/nginx/sites-enabled/gis
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx
```

## 4. Deploy (sebagai `gis`; jalankan ulang setiap ada update)

```bash
cd ~/gis-mapping && bash deploy/deploy.sh
pm2 startup   # sekali: jalankan perintah sudo yang dicetaknya, agar PM2 hidup lagi setelah reboot
```

## 5. Ganti password admin default (`admin@soilmap.local` / `admin123`)

```bash
cd ~/gis-mapping/backend
HASH=$(node -e "console.log(require('bcryptjs').hashSync(process.argv[1],10))" '<PASSWORD-BARU>')
psql "$(grep ^DATABASE_URL= .env | cut -d= -f2-)" -c "UPDATE users SET password_hash='$HASH' WHERE email='admin@soilmap.local';"
```

## 6. Verifikasi

```bash
bash deploy/smoke.sh http://<IP-VPS>
pm2 status && pm2 logs --lines 50
```
Lalu buka `http://<IP-VPS>` di browser: login, pilih Jawa Barat (layer N/P/K/Mg tampil), dashboard, digitasi, analisis tanah. Reboot VPS sekali untuk memastikan semuanya hidup lagi.

**Belum ada HTTPS** (tidak ada domain). Begitu domain diarahkan ke IP: ganti `server_name _;` dengan domain, lalu `apt install certbot python3-certbot-nginx && certbot --nginx -d <domain>`, dan update `FRONTEND_URL`.
