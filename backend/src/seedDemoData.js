import { pathToFileURL } from 'node:url';
import { buildApp } from './app.js';
import { config } from './config.js';
import { hashPassword } from './lib/password.js';
import { DEMO_PASSWORD, seedIfEmpty } from './seed.js';
import { isolate } from './lib/bidi.js';

const READERS = [
  { name: 'سارة خليل', phone: '0977333444' },
  { name: 'Omar Haddad', phone: '0966555111' },
  { name: 'ليلى منصور', phone: '0955222333' },
  { name: 'Karim Aziz', phone: '0944777888' },
];

const day = (n) => new Date(Date.now() + n * 86400000).toISOString().slice(0, 10);
const stamp = (n) => new Date(Date.now() + n * 86400000).toISOString().replace('T', ' ').slice(0, 19);

/**
 * Development only: fills an existing demo database with a lived-in dataset (more readers,
 * orders in every state, loans that are due soon, due today and overdue, notices).
 * Runs once: it does nothing when the extra readers already exist.
 */
export function seedDemoData({ users, books, orders, notifications }) {
  const hadi = users.byPhone('0988111222');
  const owner = users.byPhone('0999000000');
  if (!hadi || !owner || users.byPhone(READERS[0].phone)) return false;
  const list = books.list();
  if (list.length < 12) return false;
  const [sara, omar, layla, karim] = READERS.map((r) =>
    users.create({ ...r, passwordHash: hashPassword(DEMO_PASSWORD), role: 'borrower' }),
  );
  const book = (i) => list[i % list.length];

  // [reader, address, payment, status, paid, createdDaysAgo, [[bookIndex, returnInDays], ...]]
  const plan = [
    [hadi, 'حلب - الجميلية', 'cash', 'received', true, 9, [[2, 9]]],
    [hadi, 'حلب - الجميلية', 'transfer', 'returned', true, 30, [[4, -14]]],
    [
      hadi,
      'حلب - الجميلية',
      'cash',
      'preparing',
      false,
      0,
      [
        [6, 20],
        [7, 20],
      ],
    ],
    [sara, 'دمشق - المزة', 'cash', 'sent', false, 14, [[1, -3]]],
    [sara, 'دمشق - المزة', 'transfer', 'returned', true, 40, [[8, -25]]],
    [omar, 'Homs - Al-Waer', 'cash', 'sent', true, 7, [[3, 0]]],
    [omar, 'Homs - Al-Waer', 'cash', 'preparing', false, 1, [[9, 30]]],
    [omar, 'Homs - Al-Waer', 'cash', 'cancelled', false, 20, [[10, 10]]],
    [
      layla,
      'اللاذقية - الزراعة',
      'transfer',
      'received',
      true,
      5,
      [
        [5, 14],
        [11, 14],
      ],
    ],
    [layla, 'اللاذقية - الزراعة', 'cash', 'rejected', false, 12, [[0, 7]]],
    [karim, 'Aleppo - Al-Shahba', 'transfer', 'sent', true, 4, [[12, 5]]],
    [karim, 'Aleppo - Al-Shahba', 'cash', 'returned', true, 55, [[13, -40]]],
  ];
  for (const [u, address, payment, status, paid, ago, items] of plan) {
    const o = orders.create({
      userId: u.id,
      address,
      payment,
      createdAt: stamp(-ago),
      items: items.map(([b, d]) => ({ bookId: book(b).id, returnDate: day(d) })),
    });
    orders.setStatus(o.id, status);
    orders.setPaid(o.id, paid);
    if (status === 'sent' || status === 'received') for (const [b] of items) books.decrement(book(b).id);
  }

  const readers = [hadi, sara, omar, layla, karim];
  for (const r of readers) {
    notifications.add(
      r.id,
      'مرحباً بكم في المكتبة. ساعات العمل من 9 صباحاً حتى 6 مساءً.',
      'Welcome to the library. Opening hours are 9 am to 6 pm.',
    );
  }
  notifications.add(
    hadi.id,
    `تم إرسال طلبك: ${isolate('The Great Gatsby')}`,
    `Your order was sent: ${isolate('The Great Gatsby')}`,
  );
  notifications.add(
    sara.id,
    'تنبيه: تأخر موعد إرجاع كتابك، يرجى الإرجاع في أقرب وقت',
    'Reminder: your book is overdue, please return it soon',
  );
  for (const r of [sara, omar, layla, karim]) {
    notifications.add(r.id, 'تم إرسال طلبك', 'Your order was sent');
  }
  for (const r of readers) {
    notifications.add(
      r.id,
      'وصلت كتب جديدة هذا الأسبوع، تصفّحوا القائمة',
      'New books arrived this week, have a look at the catalogue',
    );
  }
  notifications.add(
    owner.id,
    `طلب استعارة جديد من ${isolate(hadi.name)}`,
    `New borrow request from ${isolate(hadi.name)}`,
  );
  notifications.add(
    owner.id,
    `طلب استعارة جديد من ${isolate('Omar Haddad')}`,
    `New borrow request from ${isolate('Omar Haddad')}`,
  );
  return true;
}

// `npm run seed:demo`: add the lived-in demo data to the development database.
if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (config.isProd) {
    console.error('seed:demo is development-only; refusing to run in production');
    process.exit(1);
  }
  const app = await buildApp();
  seedIfEmpty(app.repos);
  const done = seedDemoData(app.repos);
  console.log(done ? 'Demo data added.' : 'Nothing to do (already added, or no catalogue).');
  await app.close();
}
