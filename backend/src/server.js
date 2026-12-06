const { createApp } = require('./app');

const PORT = Number(process.env.PORT || 3000);
const HOST = process.env.HOST || '0.0.0.0';

const app = createApp();

app.listen(PORT, HOST, () => {
  console.log(`PoskoSync REST API berjalan di http://${HOST}:${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/api/health`);
});
