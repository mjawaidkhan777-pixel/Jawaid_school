import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadConfig } from './config.js';
import { createPool } from './db/pool.js';
import { migrate } from './db/migrate.js';
import { buildApp } from './app.js';

const config = loadConfig();
const db = createPool(config.databaseUrl);
await migrate(db);
const portalDir = process.env.PORTAL_DIR ?? path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../portal/dist');
const app = await buildApp(config, db, { logger: true, portalDir });
await app.listen({ port: config.port, host: '0.0.0.0' });

for (const sig of ['SIGINT', 'SIGTERM'] as const) {
  process.on(sig, async () => {
    await app.close();
    await db.end();
    process.exit(0);
  });
}
