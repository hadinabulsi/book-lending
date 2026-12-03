import { badRequest, conflict, forbidden, notFound } from '../lib/errors.js';
import { transaction } from '../db/index.js';
import { isolate } from '../lib/bidi.js';

const MAX_LOAN_DAYS = 120;
const FLOW = {
  preparing: ['sent', 'cancelled', 'rejected'],
  sent: ['received', 'returned', 'cancelled'],
  received: ['returned'],
  returned: [],
  cancelled: [],
  rejected: [],
};
const NOTICE = {
  sent: ['تم إرسال طلبك', 'Your order was sent'],
  rejected: ['تم رفض طلبك', 'Your order was rejected'],
  cancelled: ['تم إلغاء طلبك', 'Your order was cancelled'],
  returned: ['تم تسجيل إرجاع كتبك، شكراً لك', 'Your books were marked as returned, thank you'],
};

export function ordersService({ db, orders, books, users, notifications }) {
  const load = (id) => {
    const o = orders.byId(id);
    if (!o) throw notFound('Order not found');
    return o;
  };
  const canSee = (user, o) => user.role === 'owner' || o.userId === user.id;
  return {
    list: (user, opts = {}) =>
      orders.list({ ...opts, ...(user.role === 'owner' ? {} : { userId: user.id }) }),
    get(user, id) {
      const o = load(id);
      if (!canSee(user, o)) throw forbidden();
      return o;
    },
    place(user, { address, payment, items }) {
      if (user.role !== 'borrower') throw forbidden('Only borrowers can place orders');
      // Same local calendar day as the return reminders in notifications.js, not UTC midnight.
      const now = new Date();
      const today = new Date(now.getTime() - now.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
      // Window upper bound from that same local day, so it is exactly MAX_LOAN_DAYS local calendar days.
      const latest = new Date(Date.parse(today) + MAX_LOAN_DAYS * 86400000).toISOString().slice(0, 10);
      const seen = new Set();
      for (const it of items) {
        if (seen.has(it.bookId)) throw badRequest('Duplicate book in order');
        seen.add(it.bookId);
        if (it.returnDate <= today || it.returnDate > latest) {
          throw badRequest(
            `Return date must be after today and within ${MAX_LOAN_DAYS} days`,
            'bad_return_date',
          );
        }
        const b = books.byId(it.bookId);
        if (!b) throw notFound(`Book ${it.bookId} not found`);
        if (b.archived) throw conflict(`"${b.title}" is no longer available`, 'book_archived');
        if (b.quantity < 1) throw conflict(`"${b.title}" is out of stock`, 'out_of_stock');
      }
      return transaction(db, () => {
        const o = orders.create({ userId: user.id, address, payment, items });
        for (const ow of users.owners()) {
          notifications.add(
            ow.id,
            `طلب استعارة جديد من ${isolate(user.name)}`,
            `New borrow request from ${isolate(user.name)}`,
          );
        }
        return o;
      });
    },
    /**
     * Owner: any valid step (send, reject, cancel, mark returned). Reader: confirm "received"
     * on their own order, or cancel it while it is still being prepared.
     * Stock: -1 per book when sent, +1 per book when returned or cancelled after sending.
     */
    setStatus(user, id, status) {
      const o = load(id);
      if (user.role !== 'owner') {
        const mine = o.userId === user.id;
        const allowed = status === 'received' || (status === 'cancelled' && o.status === 'preparing');
        if (!mine || !allowed) {
          throw forbidden('Readers can only confirm receipt of, or cancel, their own orders');
        }
      }
      if (o.status === status) return o;
      if (!FLOW[o.status].includes(status))
        throw conflict(`Cannot go from ${o.status} to ${status}`, 'bad_transition');
      return transaction(db, () => {
        if (status === 'sent') {
          for (const it of o.items) {
            if (!books.decrement(it.bookId)) throw conflict(`"${it.title}" is out of stock`, 'out_of_stock');
          }
        }
        const wasOut = o.status === 'sent' || o.status === 'received';
        if (wasOut && (status === 'returned' || status === 'cancelled')) {
          for (const it of o.items) books.increment(it.bookId);
        }
        orders.setStatus(id, status);
        if (NOTICE[status] && user.role === 'owner') notifications.add(o.userId, ...NOTICE[status]);
        if (user.role !== 'owner' && status === 'cancelled') {
          for (const ow of users.owners()) {
            notifications.add(
              ow.id,
              `ألغى ${isolate(o.userName)} طلبه رقم ${o.id}`,
              `${isolate(o.userName)} cancelled order #${o.id}`,
            );
          }
        }
        return orders.byId(id);
      });
    },
    setPaid(id, paid) {
      const o = load(id);
      if (o.status === 'cancelled' || o.status === 'rejected')
        throw conflict('Cannot change payment on a cancelled or rejected order', 'bad_payment_state');
      orders.setPaid(id, paid);
      return orders.byId(id);
    },
  };
}
