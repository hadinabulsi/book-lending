// Single source of truth for order statuses: the SQL CHECK, request validation and reports derive from it.
export const ORDER_STATUSES = ['preparing', 'sent', 'received', 'returned', 'cancelled', 'rejected'];
