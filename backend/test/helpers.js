import { fileURLToPath } from 'node:url';
import { buildApp } from '../src/app.js';
import { openDb } from '../src/db/index.js';
import { seedIfEmpty } from '../src/seed.js';

// Frozen copy of the shipped snapshot on purpose, so `npm run seed` cannot rewrite what the tests assert.
const FIXTURE = fileURLToPath(new URL('./fixtures/catalog-snapshot.json', import.meta.url));

export const call = (app, method, url, headers, payload) => app.inject({ method, url, headers, payload });

export async function makeApp(overrides = {}) {
  const app = await buildApp({ db: openDb(':memory:'), minGapMs: 0, ...overrides });
  seedIfEmpty(app.repos, FIXTURE);
  return app;
}
async function login(app, phone, password = 'demo1234') {
  const r = await app.inject({ method: 'POST', url: '/auth/login', payload: { phone, password } });
  return { Authorization: `Bearer ${r.json().token}` };
}
export const ownerH = (app) => login(app, '0999000000');
export const borrowerH = (app) => login(app, '0988111222');

export const daysFromNow = (n) => new Date(Date.now() + n * 86400000).toISOString().slice(0, 10);
