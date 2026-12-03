import { DatabaseSync } from 'node:sqlite';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { isolateOldNotice } from '../lib/bidi.js';
import { ORDER_STATUSES } from '../lib/statuses.js';

// Statuses allowed by the pre-migration CHECK (before returned/cancelled/rejected existed).
const LEGACY_STATUS_SQL = "('preparing','sent','received')";
const STATUS_SQL = `(${ORDER_STATUSES.map((s) => `'${s}'`).join(',')})`;

const SCHEMA = `
PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('owner','borrower')),
  active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE
);
CREATE TABLE IF NOT EXISTS books (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  category_id INTEGER NOT NULL REFERENCES categories(id),
  quantity INTEGER NOT NULL CHECK (quantity >= 0),
  price REAL NOT NULL CHECK (price >= 0),
  description TEXT NOT NULL DEFAULT '',
  cover_url TEXT,
  external_id TEXT UNIQUE,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS favorites (
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
  PRIMARY KEY (user_id, book_id)
);
CREATE TABLE IF NOT EXISTS orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id),
  address TEXT NOT NULL,
  payment TEXT NOT NULL CHECK (payment IN ('cash','transfer')),
  status TEXT NOT NULL DEFAULT 'preparing' CHECK (status IN ${STATUS_SQL}),
  paid INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS order_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  book_id INTEGER NOT NULL REFERENCES books(id),
  return_date TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS notifications (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  text_ar TEXT NOT NULL,
  text_en TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS external_cache (
  key TEXT PRIMARY KEY,
  payload TEXT NOT NULL,
  fetched_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_orders_user ON orders(user_id);
CREATE INDEX IF NOT EXISTS idx_items_order ON order_items(order_id);
`;

/** Opens (and migrates) the SQLite database. Use ':memory:' in tests. */
export function openDb(path) {
  if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
  const db = new DatabaseSync(path);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000;');
  db.exec(SCHEMA);
  migrate(db);
  return db;
}

const hasColumn = (db, table, col) =>
  db
    .prepare(`PRAGMA table_info(${table})`)
    .all()
    .some((c) => c.name === col);

/** Brings a database created by an older version up to date (new columns, wider status list). */
function migrate(db) {
  const noticeVersion = db.prepare('PRAGMA user_version').get().user_version;
  if (!hasColumn(db, 'users', 'active'))
    db.exec('ALTER TABLE users ADD COLUMN active INTEGER NOT NULL DEFAULT 1');
  if (!hasColumn(db, 'books', 'archived'))
    db.exec('ALTER TABLE books ADD COLUMN archived INTEGER NOT NULL DEFAULT 0');
  // Notices stored before name isolation existed: wrap the names so they render in order.
  if (noticeVersion < 1) {
    const upd = db.prepare('UPDATE notifications SET text_ar = ?, text_en = ? WHERE id = ?');
    for (const n of db.prepare('SELECT id, text_ar, text_en FROM notifications').all()) {
      const ar = isolateOldNotice(n.text_ar);
      const en = isolateOldNotice(n.text_en);
      if (ar !== n.text_ar || en !== n.text_en) upd.run(ar, en, n.id);
    }
    db.exec('PRAGMA user_version = 1');
  }
  const ordersSql = db.prepare("SELECT sql FROM sqlite_master WHERE name = 'orders'").get().sql;
  if (!ordersSql.includes("'cancelled'")) {
    // SQLite cannot change a CHECK constraint: rebuild the table and copy the rows.
    const wider = ordersSql
      .replace('CREATE TABLE orders', 'CREATE TABLE orders_new')
      .replace(LEGACY_STATUS_SQL, STATUS_SQL);
    db.exec('PRAGMA foreign_keys = OFF');
    try {
      db.exec(`BEGIN; ${wider}; INSERT INTO orders_new SELECT * FROM orders; DROP TABLE orders;
        ALTER TABLE orders_new RENAME TO orders; CREATE INDEX IF NOT EXISTS idx_orders_user ON orders(user_id); COMMIT;`);
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    } finally {
      db.exec('PRAGMA foreign_keys = ON');
    }
  }
}

/** Runs fn inside a transaction; rolls back if it throws. */
export function transaction(db, fn) {
  db.exec('BEGIN');
  try {
    const r = fn();
    db.exec('COMMIT');
    return r;
  } catch (e) {
    db.exec('ROLLBACK');
    throw e;
  }
}
