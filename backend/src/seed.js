import { fileURLToPath, pathToFileURL } from 'node:url';
import { buildApp } from './app.js';
import { config } from './config.js';
import { transaction } from './db/index.js';
import { hashPassword } from './lib/password.js';
import { CATALOGUE, fetchCatalogue, loadSnapshot, saveSnapshot } from './services/catalogSeeder.js';
import { openLibraryService } from './services/openLibrary.js';

// Demo accounts exist only in development (SEED_DEMO). Never seed them in production.
export const DEMO_PASSWORD = 'demo1234';

/** Last successful Open Library fetch, kept in the repo so a fresh install works offline. */
export const SNAPSHOT_PATH = fileURLToPath(new URL('./seed/catalog-snapshot.json', import.meta.url));

/** Creates the two demo users and one sample order (if there are books). */
export function seedDemoUsers({ users }) {
  if (users.byPhone('0999000000')) return false;
  users.create({
    name: 'صاحب المكتبة',
    phone: '0999000000',
    passwordHash: hashPassword(DEMO_PASSWORD),
    role: 'owner',
  });
  users.create({
    name: 'هادي',
    phone: '0988111222',
    passwordHash: hashPassword(DEMO_PASSWORD),
    role: 'borrower',
  });
  return true;
}

/** Adds the given books (from Open Library data) that are not in the catalogue yet. */
export function importBooks({ books }, list) {
  let n = 0;
  for (const b of list) {
    if (!b.externalId || books.byExternalId(b.externalId)) continue;
    books.create(b);
    n++;
  }
  return n;
}

/** One "already sent" order so reports and the orders screen have data. */
export function seedSampleOrder({ users, books, orders }) {
  const hadi = users.byPhone('0988111222');
  const first = books.list()[0];
  if (!hadi || !first || orders.list().length) return;
  const created = new Date(Date.now() - 12 * 86400000).toISOString().replace('T', ' ').slice(0, 19);
  const ret = new Date(Date.now() + 2 * 86400000).toISOString().slice(0, 10);
  const o = orders.create({
    userId: hadi.id,
    address: 'حلب - الجميلية',
    payment: 'cash',
    items: [{ bookId: first.id, returnDate: ret }],
    createdAt: created,
  });
  orders.setStatus(o.id, 'sent');
  orders.setPaid(o.id, true);
  books.decrement(first.id);
}

/**
 * Server start-up seeding, offline and instant: the catalogue always, demo users + a sample
 * order only when config.seedDemo. Run `npm run seed` to refresh the live snapshot.
 */
export function seedIfEmpty(repos, snapshotPath = SNAPSHOT_PATH, db) {
  if (repos.books.count() === 0) {
    const importAll = () => importBooks(repos, loadSnapshot(snapshotPath));
    // One transaction so a crash mid-import cannot leave a half-filled catalogue behind.
    if (db) transaction(db, importAll);
    else importAll();
  }
  if (!config.seedDemo) return false;
  const created = seedDemoUsers(repos);
  if (created) seedSampleOrder(repos);
  return created;
}

/** Saves the snapshot only for a complete run; a partial one would shrink the offline catalogue. */
export function saveCompleteSnapshot(path, list, log = console.log) {
  if (list.length !== CATALOGUE.length) {
    log(`Open Library returned ${list.length}/${CATALOGUE.length} books; keeping the existing snapshot.`);
    return false;
  }
  saveSnapshot(path, list);
  log(`Snapshot saved: ${list.length} books.`);
  return true;
}

// `npm run seed`: fetch the catalogue live from Open Library (cached), save the snapshot, fill the DB.
if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const app = await buildApp();
  const ol = openLibraryService({
    cache: app.repos.cache,
    userAgent: config.openLibraryUserAgent,
    ttlMs: config.openLibraryTtlMs,
  });
  const list = await fetchCatalogue(ol, { log: console.log });
  const complete = saveCompleteSnapshot(SNAPSHOT_PATH, list);
  if (config.seedDemo) {
    seedDemoUsers(app.repos);
  }
  console.log(
    `${importBooks(app.repos, complete ? list : loadSnapshot(SNAPSHOT_PATH))} books added to the database.`,
  );
  if (config.seedDemo) {
    seedSampleOrder(app.repos);
  }
  await app.close();
}
