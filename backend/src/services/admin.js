import { badRequest, conflict, notFound } from '../lib/errors.js';
import { hashPassword } from '../lib/password.js';
import { publicUser } from '../repositories/users.js';

/** Owner-only: user management and custom notices. */
export function adminService({ users, notifications }) {
  const load = (id) => {
    const u = users.byId(id);
    if (!u) throw notFound('User not found');
    return u;
  };
  return {
    list: () =>
      users.list().map((u) => ({ ...publicUser(u), orderCount: u.orderCount, openLoans: u.openLoans })),
    /** Rename, enable/disable, change role or reset the password. Owners cannot lock themselves out. */
    update(actor, id, { name, role, active, password }) {
      const u = load(id);
      const losesOwner = u.role === 'owner' && (role === 'borrower' || active === false);
      if (losesOwner) {
        if (u.id === actor.id) throw conflict('You cannot disable or demote yourself', 'self_lockout');
      }
      const patch = {};
      if (name !== undefined) patch.name = name.trim();
      if (role !== undefined) patch.role = role;
      if (active !== undefined) patch.active = active;
      if (password !== undefined) patch.passwordHash = hashPassword(password);
      return publicUser(users.update(id, patch));
    },
    /** Sends a custom notice to one reader, or to every active reader. */
    notify({ text, userId }) {
      const targets = userId ? [load(userId)] : users.list().filter((u) => u.role === 'borrower' && u.active);
      if (userId && targets[0].role !== 'borrower') throw badRequest('Notices go to readers');
      if (userId && !targets[0].active) throw badRequest('Notices go to active readers');
      for (const t of targets) notifications.add(t.id, text, text);
      return { sent: targets.length };
    },
  };
}
