export function ordersRepo(db) {
  const itemsFor = (orderIds) => {
    const items = [];
    // SQLite rejects more than 32766 bound values, so read the ids in chunks.
    for (let i = 0; i < orderIds.length; i += 500) {
      const chunk = orderIds.slice(i, i + 500);
      const marks = chunk.map(() => '?').join(',');
      items.push(
        ...db
          .prepare(
            `SELECT i.order_id AS orderId, i.book_id AS bookId, b.title, b.author, b.cover_url AS coverUrl, c.name AS category, i.return_date AS returnDate
      FROM order_items i JOIN books b ON b.id = i.book_id JOIN categories c ON c.id = b.category_id
      WHERE i.order_id IN (${marks}) ORDER BY i.order_id, i.id`,
          )
          .all(...chunk),
      );
    }
    return items;
  };
  const hydrate = (r, items) =>
    r && {
      id: r.id,
      userId: r.user_id,
      userName: r.user_name,
      address: r.address,
      payment: r.payment,
      status: r.status,
      paid: !!r.paid,
      createdAt: r.created_at,
      items,
    };
  /** One item query for all rows, grouped by order id, so a list does not run one query per order. */
  const hydrateAll = (rows) => {
    const grouped = new Map();
    for (const { orderId, ...item } of itemsFor(rows.map((r) => r.id))) {
      if (!grouped.has(orderId)) grouped.set(orderId, []);
      grouped.get(orderId).push(item);
    }
    return rows.map((r) => hydrate(r, grouped.get(r.id) || []));
  };
  const BASE = 'SELECT o.*, u.name AS user_name FROM orders o JOIN users u ON u.id = o.user_id';
  return {
    byId: (id) => {
      const r = db.prepare(`${BASE} WHERE o.id = ?`).get(id);
      return r ? hydrateAll([r])[0] : r;
    },
    list: ({ userId, openOnly, limit } = {}) => {
      const where = [];
      const args = [];
      if (userId) {
        where.push('o.user_id = ?');
        args.push(userId);
      }
      if (openOnly) where.push("o.status IN ('sent','received')");
      const filter = where.length ? `WHERE ${where.join(' AND ')}` : '';
      if (limit) args.push(limit);
      const lim = limit ? ' LIMIT ?' : '';
      return hydrateAll(db.prepare(`${BASE} ${filter} ORDER BY o.id DESC${lim}`).all(...args));
    },
    create({ userId, address, payment, items, createdAt }) {
      const r = createdAt
        ? db
            .prepare('INSERT INTO orders (user_id, address, payment, created_at) VALUES (?,?,?,?)')
            .run(userId, address, payment, createdAt)
        : db
            .prepare('INSERT INTO orders (user_id, address, payment) VALUES (?,?,?)')
            .run(userId, address, payment);
      const ins = db.prepare('INSERT INTO order_items (order_id, book_id, return_date) VALUES (?,?,?)');
      for (const it of items) ins.run(r.lastInsertRowid, it.bookId, it.returnDate);
      return this.byId(r.lastInsertRowid);
    },
    setStatus: (id, status) => db.prepare('UPDATE orders SET status = ? WHERE id = ?').run(status, id),
    setPaid: (id, paid) => db.prepare('UPDATE orders SET paid = ? WHERE id = ?').run(paid ? 1 : 0, id),
    /** Orders in a period, scoped to a user for readers. */
    inPeriod({ userId, sinceIso }) {
      return hydrateAll(
        db
          .prepare(`${BASE} WHERE o.created_at >= ? ${userId ? 'AND o.user_id = ?' : ''}`)
          .all(...(userId ? [sinceIso, userId] : [sinceIso])),
      );
    },
  };
}
