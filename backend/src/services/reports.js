import { ORDER_STATUSES } from '../lib/statuses.js';

export function reportsService({ orders, books }) {
  return {
    summary(user, days) {
      const since = new Date(Date.now() - days * 86400000).toISOString().replace('T', ' ').slice(0, 19);
      const os = orders.inPeriod({ userId: user.role === 'owner' ? null : user.id, sinceIso: since });
      const byCategory = {};
      const byStatus = Object.fromEntries(ORDER_STATUSES.map((s) => [s, 0]));
      // Only orders whose stock actually left the shelf count as borrowed.
      const OUT = new Set(['sent', 'received', 'returned']);
      let borrowed = 0;
      for (const o of os) {
        byStatus[o.status]++;
        if (!OUT.has(o.status)) continue;
        for (const i of o.items) {
          borrowed++;
          byCategory[i.category] = (byCategory[i.category] || 0) + 1;
        }
      }
      return {
        days,
        orders: os.length,
        borrowed,
        byCategory,
        byStatus,
        ...(user.role === 'owner' ? { lowStock: books.lowStock(1) } : {}),
      };
    },
  };
}
