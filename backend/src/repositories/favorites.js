import { SELECT, hydrate } from './books.js';

export function favoritesRepo(db) {
  return {
    list: (userId) =>
      db
        .prepare(`${SELECT} JOIN favorites f ON f.book_id = b.id WHERE f.user_id = ? ORDER BY b.id`)
        .all(userId)
        .map(hydrate),
    add: (userId, bookId) =>
      db.prepare('INSERT OR IGNORE INTO favorites (user_id, book_id) VALUES (?,?)').run(userId, bookId),
    remove: (userId, bookId) =>
      db.prepare('DELETE FROM favorites WHERE user_id = ? AND book_id = ?').run(userId, bookId),
  };
}
