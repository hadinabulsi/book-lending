import test from 'node:test';
import assert from 'node:assert/strict';
import { makeApp, ownerH, borrowerH, daysFromNow } from './helpers.js';
import { notificationsService } from '../src/services/notifications.js';
import { mapDoc } from '../src/services/openLibrary.js';

const call = (app, method, url, headers, payload) => app.inject({ method, url, headers, payload });
const register = async (app, name, phone) => {
  const r = await call(
    app,
    'POST',
    '/auth/register',
    {},
    { name, phone, password: 'password1', role: 'borrower' },
  );
  return { Authorization: `Bearer ${r.json().token}` };
};
const order = (app, h, bookId) =>
  call(app, 'POST', '/orders', h, {
    address: 'Aleppo',
    payment: 'cash',
    items: [{ bookId, returnDate: daysFromNow(10) }],
  });

test('login: unknown phone and wrong password give the same answer', async () => {
  const app = await makeApp();
  const a = await call(app, 'POST', '/auth/login', {}, { phone: '0911111111', password: 'whatever1' });
  const b = await call(app, 'POST', '/auth/login', {}, { phone: '0988111222', password: 'wrongpass1' });
  assert.equal(a.statusCode, 401);
  assert.equal(b.statusCode, 401);
  assert.deepEqual(a.json(), b.json());
  await app.close();
});

test('a password change by the owner ends the old session of that user', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  assert.equal((await call(app, 'GET', '/auth/me', b)).statusCode, 200);
  const users = (await call(app, 'GET', '/users', o)).json().users;
  const reader = users.find((u) => u.phone === '0988111222');
  const r = await call(app, 'PATCH', `/users/${reader.id}`, o, { password: 'brandnewpass1' });
  assert.equal(r.statusCode, 200);
  assert.equal((await call(app, 'GET', '/auth/me', b)).statusCode, 401);
  const again = await call(
    app,
    'POST',
    '/auth/login',
    {},
    { phone: '0988111222', password: 'brandnewpass1' },
  );
  assert.equal(again.statusCode, 200);
  await app.close();
});

test('blank names, titles, addresses and notices are rejected', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const reg = await call(
    app,
    'POST',
    '/auth/register',
    {},
    { name: '   ', phone: '0922222222', password: 'password1', role: 'borrower' },
  );
  assert.equal(reg.statusCode, 400);
  const book = { title: '  ', author: 'A', category: 'C', quantity: 1, price: 10 };
  assert.equal((await call(app, 'POST', '/books', o, book)).statusCode, 400);
  const bad = await call(app, 'POST', '/orders', b, {
    address: '   ',
    payment: 'cash',
    items: [{ bookId: 1, returnDate: daysFromNow(5) }],
  });
  assert.equal(bad.statusCode, 400);
  assert.equal((await call(app, 'POST', '/notices', o, { text: '   ' })).statusCode, 400);
  await app.close();
});

test('roles: readers cannot reach owner routes, owners cannot place orders, orders are private', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const other = await register(app, 'Other Reader', '0933333333');
  for (const [m, u, p] of [
    ['GET', '/users'],
    ['POST', '/books', { title: 't', author: 'a', category: 'c', quantity: 1, price: 1 }],
    ['POST', '/notices', { text: 'x' }],
    ['GET', '/catalog/search?q=dune'],
    ['PATCH', '/orders/1/paid', { paid: true }],
  ]) {
    assert.equal((await call(app, m, u, b, p)).statusCode, 403, `${m} ${u}`);
  }
  assert.equal((await order(app, o, 1)).statusCode, 403);
  const placed = (await order(app, b, 2)).json().order;
  assert.equal((await call(app, 'GET', `/orders/${placed.id}`, other)).statusCode, 403);
  assert.equal((await call(app, 'GET', '/orders', other)).json().orders.length, 0);
  assert.equal(
    (await call(app, 'PATCH', `/orders/${placed.id}/status`, other, { status: 'cancelled' })).statusCode,
    403,
  );
  assert.equal((await call(app, 'GET', '/users')).statusCode, 401);
  await app.close();
});

test('roles: a role change applies at once to the token already in use', async () => {
  const app = await makeApp({ config: { ownerInviteCode: 'secret-code-1' } });
  const o = await ownerH(app);
  const reader = await register(app, 'Reader', '0933333333');
  const users = (await call(app, 'GET', '/users', o)).json().users;
  const readerId = users.find((u) => u.phone === '0933333333').id;
  assert.equal((await call(app, 'GET', '/users', reader)).statusCode, 403);
  assert.equal((await call(app, 'PATCH', `/users/${readerId}`, o, { role: 'owner' })).statusCode, 200);
  assert.equal((await call(app, 'GET', '/users', reader)).statusCode, 200); // same token, new role
  const second = (
    await call(
      app,
      'POST',
      '/auth/register',
      {},
      {
        name: 'Owner Two',
        phone: '0933333334',
        password: 'password1',
        role: 'owner',
        inviteCode: 'secret-code-1',
      },
    )
  ).json();
  const secondH = { Authorization: `Bearer ${second.token}` };
  assert.equal((await call(app, 'GET', '/users', secondH)).statusCode, 200);
  assert.equal(
    (await call(app, 'PATCH', `/users/${second.user.id}`, o, { role: 'borrower' })).statusCode,
    200,
  );
  assert.equal((await call(app, 'GET', '/users', secondH)).statusCode, 403); // demoted
  await app.close();
});

test('stock: cancel after sending gives the copy back, repeated sends take one copy once', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const qty = async () => (await call(app, 'GET', '/books/2', o)).json().book.quantity;
  const start = await qty();
  const id = (await order(app, b, 2)).json().order.id;
  await call(app, 'PATCH', `/orders/${id}/status`, o, { status: 'sent' });
  await call(app, 'PATCH', `/orders/${id}/status`, o, { status: 'sent' });
  assert.equal(await qty(), start - 1);
  await call(app, 'PATCH', `/orders/${id}/status`, o, { status: 'cancelled' });
  assert.equal(await qty(), start);
  await call(app, 'PATCH', `/orders/${id}/status`, o, { status: 'cancelled' });
  assert.equal(await qty(), start);
  assert.equal((await call(app, 'PATCH', `/orders/${id}/status`, o, { status: 'sent' })).statusCode, 409);
  await app.close();
});

test('stock: sending a second order for the last copy is refused', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const id = (
    await call(app, 'POST', '/books', o, {
      title: 'One Copy',
      author: 'A',
      category: 'C',
      quantity: 1,
      price: 10,
    })
  ).json().book.id;
  const a = (await order(app, b, id)).json().order.id;
  const c = (await order(app, b, id)).json().order.id;
  assert.equal((await call(app, 'PATCH', `/orders/${a}/status`, o, { status: 'sent' })).statusCode, 200);
  assert.equal((await call(app, 'GET', `/books/${id}`, o)).json().book.quantity, 0);
  const second = await call(app, 'PATCH', `/orders/${c}/status`, o, { status: 'sent' });
  assert.equal(second.statusCode, 409);
  assert.equal(second.json().error, 'out_of_stock');
  assert.equal((await call(app, 'GET', `/books/${id}`, o)).json().book.quantity, 0);
  await app.close();
});

test('stock: a multi-book send is all-or-nothing when a later book is out of stock', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const mk = async (title, quantity) =>
    (await call(app, 'POST', '/books', o, { title, author: 'A', category: 'C', quantity, price: 10 })).json()
      .book.id;
  const first = await mk('Book A', 2);
  const empty = await mk('Book B', 1);
  const ret = daysFromNow(10);
  const one = (
    await call(app, 'POST', '/orders', b, {
      address: 'Aleppo',
      payment: 'cash',
      items: [{ bookId: empty, returnDate: ret }],
    })
  ).json().order.id;
  const both = (
    await call(app, 'POST', '/orders', b, {
      address: 'Aleppo',
      payment: 'cash',
      items: [
        { bookId: first, returnDate: ret },
        { bookId: empty, returnDate: ret },
      ],
    })
  ).json().order.id;
  await call(app, 'PATCH', `/orders/${one}/status`, o, { status: 'sent' }); // Book B now 0
  const send = await call(app, 'PATCH', `/orders/${both}/status`, o, { status: 'sent' });
  assert.equal(send.statusCode, 409);
  assert.equal((await call(app, 'GET', `/books/${first}`, o)).json().book.quantity, 2); // rolled back
  assert.equal((await call(app, 'GET', `/books/${empty}`, o)).json().book.quantity, 0);
  await app.close();
});

test('reminders say due today and overdue instead of negative days', () => {
  const now = new Date('2026-12-10T12:00:00Z');
  const mk = (returnDate) => ({
    list: () => [{ status: 'sent', items: [{ title: 'Dune', returnDate }] }],
  });
  const run = (returnDate) =>
    notificationsService({ notifications: { list: () => [] }, orders: mk(returnDate) }, () => now).list({
      id: 1,
      role: 'borrower',
    })[0];
  assert.match(run('2026-12-13').en, /3 day\(s\) left/);
  assert.match(run('2026-12-10').en, /due back today/);
  assert.match(run('2026-12-07').en, /3 day\(s\) overdue/);
  assert.doesNotMatch(run('2026-12-07').ar, /-/);
});

test('reminders compare local calendar days: due yesterday at 01:00 local is overdue', () => {
  // built from local time (no Z), so local time is 01:00 on 2026-12-11 on any machine
  const now = new Date('2026-12-11T01:00:00');
  const orders = {
    list: () => [{ status: 'sent', items: [{ title: 'Dune', returnDate: '2026-12-10' }] }],
  };
  const [rem] = notificationsService({ notifications: { list: () => [] }, orders }, () => now).list({
    id: 1,
    role: 'borrower',
  });
  assert.match(rem.en, /1 day\(s\) overdue/);
  assert.match(rem.ar, /1 يوم/);
});

test('catalog: author may be a plain string, a list, or missing', () => {
  assert.equal(mapDoc({ title: 'T', author_name: 'Single Author' }).author, 'Single Author');
  assert.equal(mapDoc({ title: 'T', author_name: ['First', 'Second'] }).author, 'First');
  assert.equal(mapDoc({ title: 'T' }).author, 'Unknown');
});
