import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  WORK_IDS,
  CATALOGUE,
  deriveCategory,
  generateStockAndPrice,
  fetchCatalogue,
  saveSnapshot,
  loadSnapshot,
} from '../src/services/catalogSeeder.js';
import { importBooks, seedIfEmpty, saveCompleteSnapshot } from '../src/seed.js';
import { openDb } from '../src/db/index.js';
import { buildApp } from '../src/app.js';
import { loadConfig } from '../src/config.js';

const FIXTURE = fileURLToPath(new URL('./fixtures/catalog-snapshot.json', import.meta.url));

test('generateStockAndPrice is deterministic and in range', () => {
  const a = generateStockAndPrice('OL1W');
  assert.deepEqual(a, generateStockAndPrice('OL1W'));
  assert.ok(a.quantity >= 1 && a.quantity <= 5);
  assert.ok(a.price >= 8000 && a.price <= 45000);
});

const doc = (id, cover) => ({
  externalId: `/works/${id}`,
  title: `Title ${id}`,
  author: 'Some Author',
  category: 'Fiction',
  description: '',
  coverUrl: cover,
});
const fakeOl = {
  search: async (q) => {
    if (q.includes('OL2W')) throw new Error('down');
    if (q.includes('OL3W')) return { results: [doc('OL3W', null)] };
    return {
      results: [
        doc(q.replace('key:/works/', '').replace(/W.*/, 'W'), 'https://covers.openlibrary.org/b/id/5-M.jpg'),
      ],
    };
  },
  work: async () => ({ description: '"> Desc' }),
};

test('pinned id list is well formed', () => {
  assert.ok(WORK_IDS.length >= 15);
  for (const id of WORK_IDS) assert.match(id, /^OL\d+W$/);
  assert.equal(new Set(WORK_IDS).size, WORK_IDS.length);
});

test('fetchCatalogue retries a transient search failure instead of dropping the book', async () => {
  let calls = 0;
  const ol = {
    search: async () => {
      calls++;
      if (calls === 1) throw new Error('transient');
      return { results: [doc('OL1W', 'https://covers.openlibrary.org/b/id/5-M.jpg')] };
    },
    work: async () => ({ description: 'Desc' }),
  };
  const books = await fetchCatalogue(ol, { ids: ['OL1W'] });
  assert.deepEqual(
    books.map((b) => b.externalId),
    ['/works/OL1W'],
  );
  assert.equal(calls, 2);
});

test('fetchCatalogue takes every field from Open Library and skips failures and coverless works', async () => {
  const books = await fetchCatalogue(fakeOl, { ids: ['OL1W', 'OL2W', 'OL3W', 'OL4W'] });
  assert.deepEqual(
    books.map((b) => b.externalId),
    ['/works/OL1W', '/works/OL4W'],
  );
  assert.equal(books[0].title, 'Title OL1W');
  assert.equal(books[0].author, 'Some Author');
  assert.equal(books[0].description, 'Desc');
  assert.match(books[0].coverUrl, /covers\.openlibrary\.org\/b\/id\/\d+-M\.jpg/);
  assert.ok(books[0].quantity >= 1 && books[0].price >= 8000);
  const f = join(mkdtempSync(join(tmpdir(), 'snap-')), 's.json');
  saveSnapshot(f, books);
  assert.equal(loadSnapshot(f)[0].externalId, books[0].externalId);
  assert.deepEqual(loadSnapshot(join(tmpdir(), 'missing-snapshot.json')), []);
});

test('seedIfEmpty imports the catalogue once, then a second call adds nothing', async () => {
  const app = await buildApp({ db: openDb(':memory:'), minGapMs: 0 });
  assert.equal(app.repos.books.count(), 0);
  const first = seedIfEmpty(app.repos, FIXTURE, app.db);
  const counts = {
    books: app.repos.books.count(),
    users: app.repos.users.list().length,
    orders: app.repos.orders.list().length,
  };
  assert.ok(counts.books > 0);
  assert.equal(first, counts.users > 0); // true only when demo accounts were seeded (SEED_DEMO)
  const second = seedIfEmpty(app.repos, FIXTURE, app.db);
  assert.equal(second, false);
  assert.equal(app.repos.books.count(), counts.books);
  assert.equal(app.repos.users.list().length, counts.users);
  assert.equal(app.repos.orders.list().length, counts.orders);
  await app.close();
});

test('importBooks skips rows with no external id so a rerun does not grow the catalogue', async () => {
  const app = await buildApp({ db: openDb(':memory:'), minGapMs: 0 });
  const list = [
    {
      externalId: '/works/OL9W',
      title: 'Keyed',
      author: 'A',
      category: 'Fiction',
      quantity: 1,
      price: 100,
    },
    { title: 'No Key', author: 'A', category: 'Fiction', quantity: 1, price: 100 },
  ];
  assert.equal(importBooks(app.repos, list), 1);
  const count = app.repos.books.count();
  assert.equal(importBooks(app.repos, list), 0);
  assert.equal(app.repos.books.count(), count);
  await app.close();
});

test('a partial Open Library run keeps the existing snapshot', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'snap-')), 's.json');
  const full = CATALOGUE.map((e) => ({
    externalId: `/works/${e.id}`,
    title: 't',
    author: 'a',
    category: 'Fiction',
    description: '',
    coverUrl: 'x',
  }));
  saveSnapshot(file, full);
  assert.equal(
    saveCompleteSnapshot(file, full.slice(0, 3), () => {}),
    false,
  );
  assert.equal(loadSnapshot(file).length, CATALOGUE.length);
  assert.equal(
    saveCompleteSnapshot(file, full, () => {}),
    true,
  );
});

test('SEED_DEMO=true cannot create demo accounts in production', () => {
  const cfg = loadConfig({
    NODE_ENV: 'production',
    JWT_SECRET: 'x'.repeat(32),
    CORS_ORIGIN: 'https://a.example',
    OWNER_INVITE_CODE: 'code',
    SEED_DEMO: 'true',
  });
  assert.equal(cfg.seedDemo, false);
});

test("deriveCategory uses the work's own subjects, most matches wins, with a fallback", () => {
  assert.equal(deriveCategory(['Dystopias', 'Totalitarianism', 'Fiction']), 'Dystopian');
  assert.equal(deriveCategory(['Vampires', 'Horror fiction', 'Fiction']), 'Horror & Gothic');
  assert.equal(deriveCategory(['Fiction', 'Classics']), 'Fiction');
  assert.equal(deriveCategory([]), 'Fiction');
});

test('a pinned cover id replaces the default cover only where set', async () => {
  const books = await fetchCatalogue(fakeOl, { ids: [{ id: 'OL1W', cover: 777 }, 'OL4W'] });
  assert.equal(books[0].coverUrl, 'https://covers.openlibrary.org/b/id/777-M.jpg');
  assert.match(books[1].coverUrl, /b\/id\/5-M/);
  assert.ok(CATALOGUE.every((e) => !e.cover || Number.isInteger(e.cover)));
});

test('fetchCatalogue skips a not-found work that has a pinned cover instead of throwing', async () => {
  const ol = {
    search: async (q) =>
      q.includes('OL1W')
        ? { results: [] }
        : { results: [doc('OL4W', 'https://covers.openlibrary.org/b/id/5-M.jpg')] },
    work: async () => ({ description: 'Desc' }),
  };
  const books = await fetchCatalogue(ol, { ids: [{ id: 'OL1W', cover: 777 }, 'OL4W'] });
  assert.deepEqual(
    books.map((b) => b.externalId),
    ['/works/OL4W'],
  );
});

test('the snapshot has varied categories', () => {
  const snap = loadSnapshot(fileURLToPath(new URL('./fixtures/catalog-snapshot.json', import.meta.url)));
  assert.ok(new Set(snap.map((b) => b.category)).size >= 8);
});
