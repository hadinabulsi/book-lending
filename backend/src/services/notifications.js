import { isolate } from '../lib/bidi.js';

/** Stored notices plus computed return reminders for readers. */
export function notificationsService({ notifications, orders }, now = () => new Date()) {
  return {
    list(user) {
      const list = notifications.list(user.id).map((n) => ({ ...n, kind: 'notice' }));
      if (user.role === 'borrower') {
        // Compare calendar dates in the server's local day, not UTC midnight instants.
        const t = now();
        const today = new Date(t.getTime() - t.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
        const midnight = Date.parse(today);
        for (const o of orders.list({ userId: user.id, openOnly: true })) {
          for (const i of o.items) {
            const d = Math.round((Date.parse(i.returnDate) - midnight) / 86400000);
            const title = isolate(i.title);
            const [ar, en] =
              d > 0
                ? [`متبقي ${d} يوم لإرجاع كتاب «${title}»`, `${d} day(s) left to return "${title}"`]
                : d === 0
                  ? [`اليوم آخر موعد لإرجاع كتاب «${title}»`, `"${title}" is due back today`]
                  : [`تأخر إرجاع كتاب «${title}» ${-d} يوم`, `"${title}" is ${-d} day(s) overdue`];
            list.push({ id: null, kind: 'reminder', createdAt: t.toISOString(), ar, en });
          }
        }
      }
      return list;
    },
  };
}
