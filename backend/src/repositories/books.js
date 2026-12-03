export const SELECT = `SELECT b.id, b.title, b.author, c.name AS category, b.quantity, b.price,
  b.description, b.cover_url AS coverUrl, b.external_id AS externalId, b.archived
  FROM books b JOIN categories c ON c.id = b.category_id`;

export const hydrate = (r) => r && { ...r, archived: !!r.archived };

export function booksRepo(db) {
  const categoryId = (name) => {
    db.prepare('INSERT OR IGNORE INTO categories (name) VALUES (?)').run(name);
    return db.prepare('SELECT id FROM categories WHERE name = ?').get(name).id;
  };
  return {
    list({ includeArchived = false } = {}) {
      const where = includeArchived ? '' : 'WHERE b.archived = 0';
      return db.prepare(`${SELECT} ${where} ORDER BY b.id`).all().map(hydrate);
    },
    byId: (id) => hydrate(db.prepare(`${SELECT} WHERE b.id = ?`).get(id)),
    byExternalId: (x) => hydrate(db.prepare(`${SELECT} WHERE b.external_id = ?`).get(x)),
    create({
      title,
      author,
      category,
      quantity,
      price,
      description = '',
      coverUrl = null,
      externalId = null,
    }) {
      const r = db
        .prepare(
          'INSERT INTO books (title, author, category_id, quantity, price, description, cover_url, external_id) VALUES (?,?,?,?,?,?,?,?)',
        )
        .run(title, author, categoryId(category), quantity, price, description, coverUrl, externalId);
      return this.byId(r.lastInsertRowid);
    },
    update(id, f) {
      const cur = this.byId(id);
      if (!cur) return null;
      const n = { ...cur, ...f };
      db.prepare(
        'UPDATE books SET title=?, author=?, category_id=?, quantity=?, price=?, description=?, cover_url=?, archived=? WHERE id=?',
      ).run(
        n.title,
        n.author,
        categoryId(n.category),
        n.quantity,
        n.price,
        n.description,
        n.coverUrl,
        n.archived ? 1 : 0,
        id,
      );
      return this.byId(id);
    },
    decrement(id) {
      return (
        db.prepare('UPDATE books SET quantity = quantity - 1 WHERE id = ? AND quantity > 0').run(id)
          .changes === 1
      );
    },
    increment: (id) => db.prepare('UPDATE books SET quantity = quantity + 1 WHERE id = ?').run(id),
    hasOrders: (id) => !!db.prepare('SELECT 1 FROM order_items WHERE book_id = ? LIMIT 1').get(id),
    remove: (id) => db.prepare('DELETE FROM books WHERE id = ?').run(id),
    count: () => db.prepare('SELECT COUNT(*) AS n FROM books').get().n,
    lowStock: (max = 1) =>
      db.prepare('SELECT COUNT(*) AS n FROM books WHERE quantity <= ? AND archived = 0').get(max).n,
  };
}
