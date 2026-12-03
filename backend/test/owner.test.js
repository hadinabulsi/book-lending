import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { makeApp, ownerH, borrowerH, daysFromNow } from './helpers.js';
import { buildApp } from '../src/app.js';
import { openDb } from '../src/db/index.js';

const PDI = '\u2069';
const call = (app, method, url, headers, payload) => app.inject({ method, url, headers, payload });
const qty = async (app, h, id) => (await call(app, 'GET', `/books/${id}`, h)).json().book.quantity;
const place = async (app, b, bookId) =>
  (
    await call(app, 'POST', '/orders', b, {
      address: 'حلب',
      payment: 'cash',
      items: [{ bookId, returnDate: daysFromNow(20) }],
    })
  ).json().order.id;

test('owner: edit a book, stock and price; borrower cannot', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const r = await call(app, 'PATCH', '/books/3', o, { quantity: 9, price: 12345, title: 'عنوان جديد' });
  assert.equal(r.json().book.quantity, 9);
  assert.equal(r.json().book.title, 'عنوان جديد');
  assert.equal((await call(app, 'PATCH', '/books/3', await borrowerH(app), { quantity: 1 })).statusCode, 403);
});

test('owner: delete removes an unordered book, archives one with history', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  await place(app, b, 4);
  assert.equal((await call(app, 'DELETE', '/books/4', o)).json().archived, true);
  // hidden from borrowers, still visible (flagged) to the owner
  assert.equal((await call(app, 'GET', '/books/4', b)).statusCode, 404);
  assert.ok((await call(app, 'GET', '/books', b)).json().books.every((x) => x.id !== 4));
  assert.equal((await call(app, 'GET', '/books/4', o)).json().book.archived, true);
  const hard = await call(app, 'DELETE', '/books/5', o);
  assert.equal(hard.json().archived, false);
  assert.equal((await call(app, 'GET', '/books/5', o)).statusCode, 404);
  // cannot order an archived book
  assert.equal(
    (
      await call(app, 'POST', '/orders', b, {
        address: 'xyz',
        payment: 'cash',
        items: [{ bookId: 4, returnDate: daysFromNow(5) }],
      })
    ).statusCode,
    409,
  );
});

test('orders: reject, cancel, and return give stock back exactly once', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const start = await qty(app, o, 6);
  // reject while preparing: stock untouched
  const a = await place(app, b, 6);
  assert.equal((await call(app, 'PATCH', `/orders/${a}/status`, o, { status: 'rejected' })).statusCode, 200);
  assert.equal(await qty(app, o, 6), start);
  // sent then returned: -1 then +1
  const c = await place(app, b, 6);
  await call(app, 'PATCH', `/orders/${c}/status`, o, { status: 'sent' });
  assert.equal(await qty(app, o, 6), start - 1);
  await call(app, 'PATCH', `/orders/${c}/status`, b, { status: 'received' });
  assert.equal((await call(app, 'PATCH', `/orders/${c}/status`, o, { status: 'returned' })).statusCode, 200);
  assert.equal(await qty(app, o, 6), start);
  // returning twice is refused and does not add stock again
  assert.equal((await call(app, 'PATCH', `/orders/${c}/status`, o, { status: 'cancelled' })).statusCode, 409);
  assert.equal(await qty(app, o, 6), start);
  // owner cancels after sending: stock restored
  const d = await place(app, b, 6);
  await call(app, 'PATCH', `/orders/${d}/status`, o, { status: 'sent' });
  await call(app, 'PATCH', `/orders/${d}/status`, o, { status: 'cancelled' });
  assert.equal(await qty(app, o, 6), start);
  const notes = (await call(app, 'GET', '/notifications', b)).json().notifications;
  assert.ok(notes.some((n) => n.en.includes('returned')) && notes.some((n) => n.en.includes('rejected')));
});

test('orders: borrower may cancel only their own preparing order', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const a = await place(app, b, 7);
  assert.equal((await call(app, 'PATCH', `/orders/${a}/status`, b, { status: 'rejected' })).statusCode, 403);
  assert.equal((await call(app, 'PATCH', `/orders/${a}/status`, b, { status: 'cancelled' })).statusCode, 200);
  const c = await place(app, b, 7);
  await call(app, 'PATCH', `/orders/${c}/status`, o, { status: 'sent' });
  assert.equal((await call(app, 'PATCH', `/orders/${c}/status`, b, { status: 'cancelled' })).statusCode, 403);
  const notes = (await call(app, 'GET', '/notifications', o)).json().notifications;
  assert.ok(notes.some((n) => n.en.includes('cancelled order')));
});

test('users: owner lists, disables (login and token stop), cannot lock self out', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  assert.equal((await call(app, 'GET', '/users', b)).statusCode, 403);
  const users = (await call(app, 'GET', '/users', o)).json().users;
  const hadi = users.find((u) => u.phone === '0988111222');
  const me = users.find((u) => u.role === 'owner');
  const selfOff = await call(app, 'PATCH', `/users/${me.id}`, o, { active: false });
  assert.equal(selfOff.statusCode, 409);
  assert.equal(selfOff.json().error, 'self_lockout');
  const selfDemote = await call(app, 'PATCH', `/users/${me.id}`, o, { role: 'borrower' });
  assert.equal(selfDemote.statusCode, 409);
  assert.equal(selfDemote.json().error, 'self_lockout');
  assert.equal(
    (await call(app, 'PATCH', `/users/${hadi.id}`, o, { active: false })).json().user.active,
    false,
  );
  const stale = await call(app, 'GET', '/books', b); // old token stops working
  assert.equal(stale.statusCode, 401);
  assert.equal(stale.json().error, 'account_disabled');
  const login = await call(app, 'POST', '/auth/login', {}, { phone: '0988111222', password: 'demo1234' });
  assert.equal(login.statusCode, 403);
  await call(app, 'PATCH', `/users/${hadi.id}`, o, { active: true, password: 'newpass123' });
  const ok = await call(app, 'POST', '/auth/login', {}, { phone: '0988111222', password: 'newpass123' });
  assert.equal(ok.statusCode, 200);
});

test('users: one owner may demote or disable the other owner while two exist', async () => {
  const app = await makeApp({ config: { ownerInviteCode: 'secret-code-1' } });
  const o = await ownerH(app);
  const second = await call(
    app,
    'POST',
    '/auth/register',
    {},
    {
      name: 'مالك ثانٍ',
      phone: '0977000009',
      password: 'abcd1234',
      role: 'owner',
      inviteCode: 'secret-code-1',
    },
  );
  assert.equal(second.statusCode, 201);
  const demoted = await call(app, 'PATCH', `/users/${second.json().user.id}`, o, { role: 'borrower' });
  assert.equal(demoted.statusCode, 200);
  assert.equal(demoted.json().user.role, 'borrower');
  const third = (
    await call(
      app,
      'POST',
      '/auth/register',
      {},
      {
        name: 'مالك ثالث',
        phone: '0977000010',
        password: 'abcd1234',
        role: 'owner',
        inviteCode: 'secret-code-1',
      },
    )
  ).json().user;
  const off = await call(app, 'PATCH', `/users/${third.id}`, o, { active: false });
  assert.equal(off.statusCode, 200);
  assert.equal(off.json().user.active, false);
  await app.close();
});

test('notices: owner sends to one borrower or all; borrower cannot', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  assert.equal((await call(app, 'POST', '/notices', b, { text: 'x' })).statusCode, 403);
  const all = await call(app, 'POST', '/notices', o, { text: 'المكتبة مغلقة يوم الجمعة' });
  assert.equal(all.json().sent, 1);
  const notes = (await call(app, 'GET', '/notifications', b)).json().notifications;
  assert.ok(notes.some((n) => n.ar === 'المكتبة مغلقة يوم الجمعة'));
  assert.equal((await call(app, 'POST', '/notices', o, { text: 'x', userId: 999 })).statusCode, 404);
  const users = (await call(app, 'GET', '/users', o)).json().users;
  const hadi = users.find((u) => u.phone === '0988111222');
  await call(app, 'PATCH', `/users/${hadi.id}`, o, { active: false });
  assert.equal((await call(app, 'POST', '/notices', o, { text: 'x', userId: hadi.id })).statusCode, 400);
});

test('sign-up: owners always need the invite code, even on an empty database; readers do not', async () => {
  const app = await makeApp({ config: { ownerInviteCode: 'secret-code-1' } });
  const reg = (extra) =>
    call(
      app,
      'POST',
      '/auth/register',
      {},
      {
        name: 'م',
        phone: '0977000000',
        password: 'abcd1234',
        role: 'owner',
        ...extra,
      },
    );
  const noCode = await reg({});
  assert.equal(noCode.statusCode, 403);
  assert.equal(noCode.json().error, 'owner_signup_locked');
  assert.equal((await reg({ inviteCode: 'wrong' })).statusCode, 403);
  assert.equal((await reg({ inviteCode: 'secret-code-1' })).statusCode, 201);
  // a fresh, empty database is not claimable by the first stranger either
  const fresh = await buildApp({ db: openDb(':memory:'), config: { ownerInviteCode: 'secret-code-1' } });
  const freshOwner = (inviteCode) =>
    call(
      fresh,
      'POST',
      '/auth/register',
      {},
      {
        name: 'م',
        phone: '0977000001',
        password: 'abcd1234',
        role: 'owner',
        ...(inviteCode ? { inviteCode } : {}),
      },
    );
  assert.equal((await freshOwner()).statusCode, 403);
  assert.equal((await freshOwner('secret-code-1')).statusCode, 201);
  // readers still register freely, with no code
  assert.equal(
    (
      await call(
        fresh,
        'POST',
        '/auth/register',
        {},
        { name: 'قارئ', phone: '0977000002', password: 'abcd1234', role: 'borrower' },
      )
    ).statusCode,
    201,
  );
  await fresh.close();
});

test('migration: an old database gets the new columns and statuses', () => {
  const db = openDb(':memory:');
  db.exec('DROP TABLE orders; DROP TABLE order_items;');
  db.exec(`CREATE TABLE orders (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL REFERENCES users(id),
    address TEXT NOT NULL, payment TEXT NOT NULL CHECK (payment IN ('cash','transfer')),
    status TEXT NOT NULL DEFAULT 'preparing' CHECK (status IN ('preparing','sent','received')),
    paid INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL DEFAULT (datetime('now')));`);
  db.exec("INSERT INTO users (name, phone, password_hash, role) VALUES ('a','0911111111','x','owner')");
  db.exec("INSERT INTO orders (user_id, address, payment) VALUES (1,'x','cash')");
  const path = join(mkdtempSync(join(tmpdir(), 'mig-')), 'mig.db');
  db.exec(`VACUUM INTO '${path}'`);
  db.close();
  const migrated = openDb(path);
  migrated.exec("UPDATE orders SET status = 'cancelled' WHERE id = 1");
  assert.equal(migrated.prepare('SELECT status FROM orders').get().status, 'cancelled');
  migrated.close();
});

test('order items carry the real cover and author of the book', async () => {
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const url = 'https://covers.openlibrary.org/b/id/123-M.jpg';
  await call(app, 'PATCH', '/books/3', o, { coverUrl: url });
  const id = await place(app, b, 3);
  const order = (await call(app, 'GET', `/orders/${id}`, b)).json().order;
  assert.equal(order.items[0].coverUrl, url);
  assert.ok(order.items[0].author.length > 0);
  await app.close();
});

test('notices isolate names and titles so mixed-script text keeps its order', async () => {
  const { FSI } = await import('../src/lib/bidi.js');
  const app = await makeApp();
  const o = await ownerH(app);
  const b = await borrowerH(app);
  const id = await place(app, b, 3);
  const ownerNotes = (await call(app, 'GET', '/notifications', o)).json().notifications;
  const req = ownerNotes.find((n) => n.en.startsWith('New borrow request'));
  assert.ok(req.en.includes(FSI) && req.en.endsWith(PDI) && req.ar.includes(FSI));
  await call(app, 'PATCH', `/orders/${id}/status`, o, { status: 'sent' });
  const rem = (await call(app, 'GET', '/notifications', b))
    .json()
    .notifications.find((n) => n.kind === 'reminder');
  assert.ok(rem.ar.includes(`«${FSI}`) && rem.ar.includes(`${PDI}»`));
  assert.ok(rem.en.includes(`"${FSI}`) && rem.en.includes(`${PDI}"`));
  await app.close();
});

test('migration isolates names in notices stored before isolation existed', async () => {
  const { isolateOldNotice, FSI } = await import('../src/lib/bidi.js');
  assert.equal(
    isolateOldNotice('New borrow request from Sam Lee'),
    `New borrow request from ${FSI}Sam Lee${PDI}`,
  );
  assert.equal(isolateOldNotice('Sam Lee cancelled order #4'), `${FSI}Sam Lee${PDI} cancelled order #4`);
  assert.equal(isolateOldNotice('طلب استعارة جديد من Sam'), `طلب استعارة جديد من ${FSI}Sam${PDI}`);
  assert.equal(isolateOldNotice('ألغى Sam طلبه رقم 4'), `ألغى ${FSI}Sam${PDI} طلبه رقم 4`);
  assert.equal(isolateOldNotice('Your order was sent'), 'Your order was sent');
  const once = isolateOldNotice('New borrow request from Sam');
  assert.equal(isolateOldNotice(once), once);
  // and through the real migration on a file database
  const f = join(mkdtempSync(join(tmpdir(), 'mig-')), 'x.db');
  const db = openDb(f);
  db.prepare(
    "INSERT INTO users (name, phone, password_hash, role) VALUES ('U','0900000001','x','borrower')",
  ).run();
  const uid = db.prepare('SELECT id FROM users').get().id;
  db.prepare('INSERT INTO notifications (user_id, text_ar, text_en) VALUES (?,?,?)').run(
    uid,
    'طلب استعارة جديد من Sam',
    'New borrow request from Sam',
  );
  db.exec('PRAGMA user_version = 0');
  db.close();
  const db2 = openDb(f);
  const row = db2.prepare('SELECT text_en FROM notifications').get();
  assert.equal(row.text_en, `New borrow request from ${FSI}Sam${PDI}`);
  db2.close();
});
