import { buildApp } from './app.js';
import { config } from './config.js';
import { seedIfEmpty } from './seed.js';

const app = await buildApp({ logger: true });
seedIfEmpty(app.repos, undefined, app.db);

// Graceful shutdown: stop accepting requests, finish in-flight ones, close the database.
for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, async () => {
    app.log.info({ signal }, 'shutting down');
    await app.close();
    process.exit(0);
  });
}

try {
  await app.listen({ port: config.port, host: config.host });
} catch (err) {
  app.log.error(err);
  process.exit(1);
}
