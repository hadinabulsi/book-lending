import test from 'node:test';
import assert from 'node:assert/strict';
import { makeApp, ownerH, borrowerH } from './helpers.js';

const doc = {
  key: '/works/OL1W',
  title: 'Test Book',
  author_name: ['Some Author'],
  cover_i: 123,
  subject: ['Fiction', 'x'],
  first_publish_year: 1999,
};
const okFetch = (calls) => async (url, opts) => {
  calls.push({ url, ua: opts.headers['User-Agent'] });
  return { ok: true, status: 200, json: async () => ({ docs: [doc, { key: '/works/OL2W' }] }) };
};

test('catalog: maps results, sends User-Agent, caches second call, owner only', async () => {
  const calls = [];
  const app = await makeApp({ fetchImpl: okFetch(calls) });
  const o = await ownerH(app);
  const r1 = (await app.inject({ method: 'GET', url: '/catalog/search?q=Test', headers: o })).json();
  assert.equal(r1.results.length, 1); // doc without a title is dropped
  assert.equal(r1.results[0].coverUrl, 'https://covers.openlibrary.org/b/id/123-M.jpg');
  assert.equal(r1.results[0].category, 'Fiction');
  assert.equal(r1.cached, false);
  assert.match(calls[0].ua, /BookLending/);
  const r2 = (await app.inject({ method: 'GET', url: '/catalog/search?q=test', headers: o })).json();
  assert.equal(r2.cached, true);
  assert.equal(calls.length, 1);
  assert.equal(
    (await app.inject({ method: 'GET', url: '/catalog/search?q=Test', headers: await borrowerH(app) }))
      .statusCode,
    403,
  );
  await app.close();
});

test('catalog: upstream failure gives clean 502, or stale cache when available', async () => {
  let fail = false;
  const f = async () => {
    if (fail) throw new Error('network down');
    return { ok: true, status: 200, json: async () => ({ docs: [doc] }) };
  };
  const app = await makeApp({ fetchImpl: f });
  const o = await ownerH(app);
  fail = true;
  const down = await app.inject({ method: 'GET', url: '/catalog/search?q=nothing', headers: o });
  assert.equal(down.statusCode, 502);
  assert.equal(down.json().error, 'external_unavailable');
  fail = false;
  await app.inject({ method: 'GET', url: '/catalog/search?q=abc', headers: o });
  // expire the cache, then fail: stale copy is served
  app.db.exec('UPDATE external_cache SET fetched_at = 0');
  fail = true;
  const stale = (await app.inject({ method: 'GET', url: '/catalog/search?q=abc', headers: o })).json();
  assert.equal(stale.stale, true);
  assert.equal(stale.results.length, 1);
  await app.close();
});

test('catalog: a corrupt cache row is a miss, not a crash', async () => {
  const calls = [];
  const app = await makeApp({ fetchImpl: okFetch(calls) });
  const o = await ownerH(app);
  // search caches under `search:<limit>:<lowercased query>`
  app.db
    .prepare('INSERT OR REPLACE INTO external_cache (key, payload, fetched_at) VALUES (?,?,?)')
    .run('search:10:test', '{not json', Date.now());
  assert.equal(app.repos.cache.get('search:10:test', 60000), null);
  const r = (await app.inject({ method: 'GET', url: '/catalog/search?q=Test', headers: o })).json();
  assert.equal(r.cached, false); // refetched instead of throwing
  assert.equal(r.results.length, 1);
  assert.equal(calls.length, 1);
  await app.close();
});

test('cache: set prunes rows older than the retention window', async () => {
  const app = await makeApp();
  app.db
    .prepare('INSERT INTO external_cache (key, payload, fetched_at) VALUES (?,?,?)')
    .run('old:key', '1', Date.now() - 8 * 86400000);
  app.repos.cache.set('new:key', { ok: true });
  assert.equal(app.db.prepare('SELECT 1 FROM external_cache WHERE key = ?').get('old:key'), undefined);
  assert.ok(app.db.prepare('SELECT 1 FROM external_cache WHERE key = ?').get('new:key'));
  await app.close();
});

test('import: owner adds a catalog result; duplicate import is rejected; foreign cover host rejected', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const book = {
    title: 'Test Book',
    author: 'Some Author',
    category: 'Fiction',
    quantity: 2,
    price: 5000,
    coverUrl: 'https://covers.openlibrary.org/b/id/123-M.jpg',
    externalId: '/works/OL1W',
  };
  assert.equal(
    (await app.inject({ method: 'POST', url: '/books', headers: o, payload: book })).statusCode,
    201,
  );
  assert.equal(
    (await app.inject({ method: 'POST', url: '/books', headers: o, payload: book })).statusCode,
    409,
  );
  assert.equal(
    (
      await app.inject({
        method: 'POST',
        url: '/books',
        headers: o,
        payload: { ...book, externalId: '/works/OL9W', coverUrl: 'https://evil.example/x.jpg' },
      })
    ).statusCode,
    400,
  );
  await app.close();
});

test('catalog: search needs at least two characters', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  for (const q of ['', 'a']) {
    const r = await app.inject({ method: 'GET', url: `/catalog/search?q=${q}`, headers: o });
    assert.equal(r.statusCode, 400, `q="${q}"`);
  }
  await app.close();
});
