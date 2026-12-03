import test from 'node:test';
import assert from 'node:assert/strict';
import { makeApp, ownerH, borrowerH, daysFromNow } from './helpers.js';
import { loadConfig } from '../src/config.js';

test('auth: register, login, bad password, duplicate phone, bad phone format', async () => {
  const app = await makeApp();
  const reg = await app.inject({
    method: 'POST',
    url: '/auth/register',
    payload: { name: 'سارة', phone: '0933333333', password: 'abcd1234', role: 'borrower' },
  });
  assert.equal(reg.statusCode, 201);
  assert.ok(reg.json().token);
  assert.equal(reg.json().user.passwordHash, undefined);
  const dup = await app.inject({
    method: 'POST',
    url: '/auth/register',
    payload: { name: 'x', phone: '0933333333', password: 'abcd1234', role: 'borrower' },
  });
  assert.equal(dup.statusCode, 409);
  const bad = await app.inject({
    method: 'POST',
    url: '/auth/login',
    payload: { phone: '0933333333', password: 'nope' },
  });
  assert.equal(bad.statusCode, 401);
  const fmt = await app.inject({
    method: 'POST',
    url: '/auth/register',
    payload: { name: 'x', phone: '12345', password: 'abcd1234', role: 'owner' },
  });
  assert.equal(fmt.statusCode, 400);
  await app.close();
});

test('guards: no token 401, borrower cannot create books, owner cannot place orders', async () => {
  const app = await makeApp();
  assert.equal((await app.inject({ method: 'GET', url: '/books' })).statusCode, 401);
  const b = await borrowerH(app);
  const o = await ownerH(app);
  const book = { title: 'T', author: 'A', category: 'c', quantity: 1, price: 1 };
  assert.equal(
    (await app.inject({ method: 'POST', url: '/books', headers: b, payload: book })).statusCode,
    403,
  );
  assert.equal(
    (await app.inject({ method: 'POST', url: '/books', headers: o, payload: book })).statusCode,
    201,
  );
  const order = { address: 'addr', payment: 'cash', items: [{ bookId: 1, returnDate: daysFromNow(14) }] };
  assert.equal(
    (await app.inject({ method: 'POST', url: '/orders', headers: o, payload: order })).statusCode,
    403,
  );
  await app.close();
});

test('books: list, validation', async () => {
  const app = await makeApp();
  const h = await borrowerH(app);
  const all = (await app.inject({ method: 'GET', url: '/books', headers: h })).json().books;
  assert.ok(all.length >= 10);
  const o = await ownerH(app);
  const inv = await app.inject({
    method: 'POST',
    url: '/books',
    headers: o,
    payload: { title: 'x', author: 'y', category: 'c', quantity: -1, price: 1 },
  });
  assert.equal(inv.statusCode, 400);
  await app.close();
});

test('books: PATCH rejects a negative quantity or price', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const qty = await app.inject({
    method: 'PATCH',
    url: '/books/1',
    headers: o,
    payload: { quantity: -1 },
  });
  assert.equal(qty.statusCode, 400);
  const price = await app.inject({
    method: 'PATCH',
    url: '/books/1',
    headers: o,
    payload: { price: -1 },
  });
  assert.equal(price.statusCode, 400);
  await app.close();
});

test('order flow: stock decrements once on "sent", transitions enforced, notices created', async () => {
  const app = await makeApp();
  const b = await borrowerH(app);
  const o = await ownerH(app);
  const before = (await app.inject({ method: 'GET', url: '/books/2', headers: b })).json().book.quantity;
  const placed = await app.inject({
    method: 'POST',
    url: '/orders',
    headers: b,
    payload: { address: 'حلب', payment: 'transfer', items: [{ bookId: 2, returnDate: daysFromNow(30) }] },
  });
  assert.equal(placed.statusCode, 201);
  const id = placed.json().order.id;
  // stock untouched while preparing
  assert.equal(
    (await app.inject({ method: 'GET', url: '/books/2', headers: b })).json().book.quantity,
    before,
  );
  // owner got a notice
  const ownerNotes = (await app.inject({ method: 'GET', url: '/notifications', headers: o })).json()
    .notifications;
  assert.ok(ownerNotes.some((n) => n.en.includes('New borrow request')));
  // borrower cannot mark it sent
  assert.equal(
    (
      await app.inject({
        method: 'PATCH',
        url: `/orders/${id}/status`,
        headers: b,
        payload: { status: 'sent' },
      })
    ).statusCode,
    403,
  );
  // cannot skip to received
  assert.equal(
    (
      await app.inject({
        method: 'PATCH',
        url: `/orders/${id}/status`,
        headers: o,
        payload: { status: 'received' },
      })
    ).statusCode,
    409,
  );
  const sent = await app.inject({
    method: 'PATCH',
    url: `/orders/${id}/status`,
    headers: o,
    payload: { status: 'sent' },
  });
  assert.equal(sent.statusCode, 200);
  assert.equal(
    (await app.inject({ method: 'GET', url: '/books/2', headers: b })).json().book.quantity,
    before - 1,
  );
  // repeating "sent" does not decrement again
  await app.inject({ method: 'PATCH', url: `/orders/${id}/status`, headers: o, payload: { status: 'sent' } });
  assert.equal(
    (await app.inject({ method: 'GET', url: '/books/2', headers: b })).json().book.quantity,
    before - 1,
  );
  // payment status
  const paid = await app.inject({
    method: 'PATCH',
    url: `/orders/${id}/paid`,
    headers: o,
    payload: { paid: true },
  });
  assert.equal(paid.json().order.paid, true);
  // borrower sees a return reminder
  const bn = (await app.inject({ method: 'GET', url: '/notifications', headers: b })).json().notifications;
  assert.ok(bn.some((n) => n.kind === 'reminder'));
  await app.close();
});

test('orders: owner cannot change payment on a cancelled or rejected order', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const place = async () => {
    const r = await app.inject({
      method: 'POST',
      url: '/orders',
      headers: b,
      payload: { address: 'addr', payment: 'cash', items: [{ bookId: 2, returnDate: daysFromNow(14) }] },
    });
    return r.json().order.id;
  };
  for (const status of ['cancelled', 'rejected']) {
    const id = await place();
    await app.inject({
      method: 'PATCH',
      url: `/orders/${id}/status`,
      headers: o,
      payload: { status },
    });
    const r = await app.inject({
      method: 'PATCH',
      url: `/orders/${id}/paid`,
      headers: o,
      payload: { paid: true },
    });
    assert.equal(r.statusCode, 409, status);
    assert.equal(r.json().error, 'bad_payment_state');
  }
  await app.close();
});

test('orders: the same book twice in one order is rejected', async () => {
  const app = await makeApp();
  const b = await borrowerH(app);
  const r = await app.inject({
    method: 'POST',
    url: '/orders',
    headers: b,
    payload: {
      address: 'addr',
      payment: 'cash',
      items: [
        { bookId: 2, returnDate: daysFromNow(14) },
        { bookId: 2, returnDate: daysFromNow(20) },
      ],
    },
  });
  assert.equal(r.statusCode, 400);
  assert.equal(r.json().message, 'Duplicate book in order');
  await app.close();
});

test('orders: out of stock rejected, borrowers only see their own orders', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const mk = await app.inject({
    method: 'POST',
    url: '/books',
    headers: o,
    payload: { title: 'Zero', author: 'a', category: 'c', quantity: 0, price: 1 },
  });
  const bookId = mk.json().book.id;
  const r = await app.inject({
    method: 'POST',
    url: '/orders',
    headers: b,
    payload: { address: 'addr', payment: 'cash', items: [{ bookId, returnDate: daysFromNow(14) }] },
  });
  assert.equal(r.statusCode, 409);
  // another borrower cannot read Hadi's order 1
  const reg = await app.inject({
    method: 'POST',
    url: '/auth/register',
    payload: { name: 'n', phone: '0944444444', password: 'abcd1234', role: 'borrower' },
  });
  const other = { Authorization: `Bearer ${reg.json().token}` };
  assert.equal((await app.inject({ method: 'GET', url: '/orders/1', headers: other })).statusCode, 403);
  assert.equal((await app.inject({ method: 'GET', url: '/orders', headers: other })).json().orders.length, 0);
  assert.equal((await app.inject({ method: 'GET', url: '/orders', headers: o })).json().orders.length, 1);
  await app.close();
});

test('orders: a list longer than one items chunk is hydrated fully', async () => {
  const app = await makeApp();
  const hadi = app.repos.users.byPhone('0988111222');
  const bookId = app.repos.books.list()[0].id;
  // shortcut: SQLite's real bind limit is 32766; 501 orders is enough to cross the 500-row chunk.
  for (let i = 0; i < 501; i++) {
    app.repos.orders.create({
      userId: hadi.id,
      address: 'x',
      payment: 'cash',
      items: [{ bookId, returnDate: daysFromNow(20) }],
    });
  }
  const orders = app.repos.orders.list();
  assert.ok(orders.length >= 501);
  assert.ok(orders.every((o) => o.items.length === 1));
  await app.close();
});

test('orders: ?limit bounds the list and rejects out-of-range values', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  for (let i = 0; i < 3; i++) {
    await app.inject({
      method: 'POST',
      url: '/orders',
      headers: b,
      payload: { address: 'addr', payment: 'cash', items: [{ bookId: 2, returnDate: daysFromNow(14) }] },
    });
  }
  const two = await app.inject({ method: 'GET', url: '/orders?limit=2', headers: o });
  assert.equal(two.statusCode, 200);
  assert.equal(two.json().orders.length, 2);
  assert.equal((await app.inject({ method: 'GET', url: '/orders?limit=500', headers: o })).statusCode, 400);
  assert.equal((await app.inject({ method: 'GET', url: '/orders?limit=0', headers: o })).statusCode, 400);
  assert.equal((await app.inject({ method: 'GET', url: '/orders?limit=-1', headers: o })).statusCode, 400);
  await app.close();
});

test('favorites add/list/remove', async () => {
  const app = await makeApp();
  const h = await borrowerH(app);
  assert.equal((await app.inject({ method: 'PUT', url: '/favorites/3', headers: h })).statusCode, 204);
  assert.equal((await app.inject({ method: 'PUT', url: '/favorites/999', headers: h })).statusCode, 404);
  assert.equal((await app.inject({ method: 'GET', url: '/favorites', headers: h })).json().books.length, 1);
  await app.inject({ method: 'DELETE', url: '/favorites/3', headers: h });
  assert.equal((await app.inject({ method: 'GET', url: '/favorites', headers: h })).json().books.length, 0);
  await app.close();
});

test('favorites: an archived book is not returned in the favorites list', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  assert.equal((await app.inject({ method: 'PUT', url: '/favorites/3', headers: b })).statusCode, 204);
  // give the book order history so deleting it archives instead of removing it
  await app.inject({
    method: 'POST',
    url: '/orders',
    headers: b,
    payload: { address: 'addr', payment: 'cash', items: [{ bookId: 3, returnDate: daysFromNow(10) }] },
  });
  assert.equal((await app.inject({ method: 'DELETE', url: '/books/3', headers: o })).json().archived, true);
  assert.equal((await app.inject({ method: 'GET', url: '/favorites', headers: b })).json().books.length, 0);
  await app.close();
});

test('reports: owner sees low stock, counts by status and category', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const r = (await app.inject({ method: 'GET', url: '/reports/summary?days=30', headers: o })).json().report;
  assert.equal(r.orders, 1);
  assert.equal(r.byStatus.sent, 1);
  assert.equal(
    Object.values(r.byCategory).reduce((a, n) => a + n, 0),
    1,
  );
  assert.ok(r.lowStock >= 1);
  const b = (
    await app.inject({ method: 'GET', url: '/reports/summary', headers: await borrowerH(app) })
  ).json().report;
  assert.equal(b.lowStock, undefined);
  await app.close();
});

test('reports: borrowed counts sent, received and returned orders, not rejected or cancelled', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const report = async () =>
    (await app.inject({ method: 'GET', url: '/reports/summary?days=30', headers: o })).json().report;
  const place = (bookId) =>
    app.inject({
      method: 'POST',
      url: '/orders',
      headers: b,
      payload: { address: 'addr', payment: 'cash', items: [{ bookId, returnDate: daysFromNow(20) }] },
    });
  const step = (id, status) =>
    app.inject({ method: 'PATCH', url: `/orders/${id}/status`, headers: o, payload: { status } });
  // the seeded order is "sent": one borrowed book
  await step((await place(2)).json().order.id, 'sent');
  const recv = (await place(3)).json().order.id;
  await step(recv, 'sent');
  await step(recv, 'received');
  const ret = (await place(4)).json().order.id;
  await step(ret, 'sent');
  await step(ret, 'returned');
  await step((await place(5)).json().order.id, 'rejected');
  await step((await place(6)).json().order.id, 'cancelled');
  const r = await report();
  assert.equal(r.orders, 6);
  assert.equal(r.byStatus.sent, 2);
  assert.equal(r.byStatus.received, 1);
  assert.equal(r.byStatus.returned, 1);
  assert.equal(r.byStatus.rejected, 1);
  assert.equal(r.byStatus.cancelled, 1);
  // sent, received and returned each count one book; rejected/cancelled count none
  assert.equal(r.borrowed, 4);
  assert.equal(
    Object.values(r.byCategory).reduce((a, n) => a + n, 0),
    4,
  );
  await app.close();
});

test('order: return date must be in the future and within 120 days; weak password rejected', async () => {
  const app = await makeApp();
  const b = await borrowerH(app);
  // Derive the boundary from the server's LOCAL calendar day, exactly as orders.js validates it,
  // so the outcome is identical in every timezone. Date.parse on a plain YYYY-MM-DD is UTC, and
  // adding whole days keeps it a pure calendar date.
  const now = new Date();
  const localToday = new Date(now.getTime() - now.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
  const day = (offset) => new Date(Date.parse(localToday) + offset * 86400000).toISOString().slice(0, 10);
  // yesterday, today, and anything past the 120th local day are all rejected
  for (const d of [day(-1), day(0), day(121), day(500)]) {
    const r = await app.inject({
      method: 'POST',
      url: '/orders',
      headers: b,
      payload: { address: 'addr', payment: 'cash', items: [{ bookId: 2, returnDate: d }] },
    });
    assert.equal(r.statusCode, 400, d);
  }
  // the first and last valid calendar days (local tomorrow through local day 120) are accepted
  for (const d of [day(1), day(120)]) {
    const ok = await app.inject({
      method: 'POST',
      url: '/orders',
      headers: b,
      payload: { address: 'addr', payment: 'cash', items: [{ bookId: 2, returnDate: d }] },
    });
    assert.equal(ok.statusCode, 201, d);
  }
  const weak = await app.inject({
    method: 'POST',
    url: '/auth/register',
    payload: { name: 'x', phone: '0955555555', password: 'short', role: 'borrower' },
  });
  assert.equal(weak.statusCode, 400);
  await app.close();
});

test('security: headers set, unknown fields rejected, error bodies are JSON without stack traces', async () => {
  const app = await makeApp();
  const r = await app.inject({ method: 'GET', url: '/health' });
  assert.equal(r.headers['x-content-type-options'], 'nosniff');
  assert.equal(r.headers['x-frame-options'], 'DENY');
  const extra = await app.inject({
    method: 'POST',
    url: '/auth/login',
    payload: { phone: '0999000000', password: 'demo1234', role: 'owner' },
  });
  assert.equal(extra.statusCode, 400);
  const bad = await app.inject({
    method: 'GET',
    url: '/books',
    headers: { Authorization: 'Bearer garbage' },
  });
  assert.equal(bad.statusCode, 401);
  assert.equal(bad.json().error, 'unauthorized');
  assert.equal(JSON.stringify(bad.json()).includes('node_modules'), false);
  await app.close();
});

test('security: an expired token is rejected as unauthorized', async () => {
  const app = await makeApp();
  const u = app.repos.users.byPhone('0988111222');
  // exp fixed in the past via a negative expiresIn, so no wall-clock wait is needed
  const token = app.jwt.sign({ id: u.id, role: u.role }, { expiresIn: -60 });
  const r = await app.inject({
    method: 'GET',
    url: '/auth/me',
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(r.statusCode, 401);
  assert.equal(r.json().error, 'unauthorized');
  await app.close();
});

test('security: an unexpected error is a clean JSON 500 with no stack trace', async () => {
  const app = await makeApp();
  const b = await borrowerH(app);
  app.repos.books.list = () => {
    throw new Error('kaboom at C:\\secret\\path');
  };
  const r = await app.inject({ method: 'GET', url: '/books', headers: b });
  assert.equal(r.statusCode, 500);
  assert.equal(r.json().error, 'internal');
  assert.equal(r.body.includes('kaboom'), false);
  await app.close();
});

test('security: login attempts are rate limited per IP', async () => {
  const app = await makeApp({ config: { authRateMax: 3, authRateWindowMs: 60000 } });
  const codes = [];
  for (let i = 0; i < 5; i++) {
    const r = await app.inject({
      method: 'POST',
      url: '/auth/login',
      payload: { phone: '0999000000', password: 'wrongpass1' },
    });
    codes.push(r.statusCode);
  }
  assert.deepEqual(codes, [401, 401, 401, 429, 429]);
  const last = await app.inject({
    method: 'POST',
    url: '/auth/login',
    payload: { phone: '0999000000', password: 'wrongpass1' },
  });
  assert.equal(last.json().error, 'too_many_requests');
  await app.close();
});

test('config: production refuses a missing/short JWT secret, CORS list or invite code', () => {
  assert.throws(() => loadConfig({ NODE_ENV: 'prod' }), /NODE_ENV/);
  assert.throws(() => loadConfig({ NODE_ENV: 'production' }), /JWT_SECRET/);
  assert.throws(() => loadConfig({ NODE_ENV: 'production', JWT_SECRET: 'x'.repeat(32) }), /CORS_ORIGIN/);
  assert.throws(
    () =>
      loadConfig({
        NODE_ENV: 'production',
        JWT_SECRET: 'x'.repeat(32),
        CORS_ORIGIN: 'https://a.example',
      }),
    /OWNER_INVITE_CODE/,
  );
  const ok = loadConfig({
    NODE_ENV: 'production',
    JWT_SECRET: 'x'.repeat(32),
    CORS_ORIGIN: 'https://a.example',
    OWNER_INVITE_CODE: 'code',
  });
  assert.deepEqual(ok.corsOrigins, ['https://a.example']);
  assert.equal(ok.seedDemo, false);
  assert.throws(() => loadConfig({ PORT: 'abc' }), /PORT/);
});

test('borrower can confirm receipt of own sent order only', async () => {
  const app = await makeApp();
  const b = await borrowerH(app);
  // seeded order 1 is already "sent" and belongs to the seeded borrower
  const ok = await app.inject({
    method: 'PATCH',
    url: '/orders/1/status',
    headers: b,
    payload: { status: 'received' },
  });
  assert.equal(ok.statusCode, 200);
  assert.equal(ok.json().order.status, 'received');
  const reg = await app.inject({
    method: 'POST',
    url: '/auth/register',
    payload: { name: 'n', phone: '0966666666', password: 'abcd1234', role: 'borrower' },
  });
  const other = { Authorization: `Bearer ${reg.json().token}` };
  const no = await app.inject({
    method: 'PATCH',
    url: '/orders/1/status',
    headers: other,
    payload: { status: 'received' },
  });
  assert.equal(no.statusCode, 403);
  await app.close();
});
