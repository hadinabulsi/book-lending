const map = (r) =>
  r && {
    id: r.id,
    name: r.name,
    phone: r.phone,
    role: r.role,
    active: !!r.active,
    passwordHash: r.password_hash,
  };
export const publicUser = (u) => ({
  id: u.id,
  name: u.name,
  phone: u.phone,
  role: u.role,
  active: u.active,
});

export function usersRepo(db) {
  return {
    byPhone: (phone) => map(db.prepare('SELECT * FROM users WHERE phone = ?').get(phone)),
    byId: (id) => map(db.prepare('SELECT * FROM users WHERE id = ?').get(id)),
    owners: () => db.prepare("SELECT * FROM users WHERE role = 'owner' AND active = 1").all().map(map),
    list: () =>
      db
        .prepare(
          `SELECT u.*, (SELECT COUNT(*) FROM orders o WHERE o.user_id = u.id) AS order_count,
            (SELECT COUNT(*) FROM orders o WHERE o.user_id = u.id AND o.status IN ('sent','received')) AS open_loans
           FROM users u ORDER BY u.id`,
        )
        .all()
        .map((r) => ({ ...map(r), orderCount: r.order_count, openLoans: r.open_loans })),
    update(id, f) {
      const cur = this.byId(id);
      const n = { ...cur, ...f };
      db.prepare('UPDATE users SET name=?, role=?, active=?, password_hash=? WHERE id=?').run(
        n.name,
        n.role,
        n.active ? 1 : 0,
        n.passwordHash,
        id,
      );
      return this.byId(id);
    },
    create({ name, phone, passwordHash, role }) {
      const r = db
        .prepare('INSERT INTO users (name, phone, password_hash, role) VALUES (?,?,?,?)')
        .run(name, phone, passwordHash, role);
      return map(db.prepare('SELECT * FROM users WHERE id = ?').get(r.lastInsertRowid));
    },
  };
}
