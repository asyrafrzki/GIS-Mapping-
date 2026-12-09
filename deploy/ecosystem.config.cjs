// PM2: pm2 startOrReload deploy/ecosystem.config.cjs
const path = require('path');
const root = path.resolve(__dirname, '..');

module.exports = {
  apps: [
    {
      // API Postgres: auth, points, reports, dashboard, analisis-tanah (baca backend/.env)
      name: 'gis-api',
      cwd: path.join(root, 'backend'),
      script: 'src/server.js',
      node_args: '--max-old-space-size=2560', // 4 GeoJSON (~150 MB) di-cache di memori
    },
    {
      // API layer berbasis file: /api/layer(s), /api/summary, /api/compare
      name: 'gis-layer',
      cwd: root,
      script: 'server.js',
      node_args: '--max-old-space-size=2560',
      env: { PORT: 3002 },
    },
  ],
};
