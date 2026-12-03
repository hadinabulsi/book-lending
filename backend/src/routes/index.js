import * as S from '../schemas/index.js';

/** Registers every route. Guards: `auth` = any logged-in user, `owner` = owner role only. */
export function registerRoutes(app, svc, { db, authLimit }) {
  const auth = { onRequest: [app.authenticate] };
  const owner = { onRequest: [app.authenticate, app.requireRole('owner')] };
  const borrower = { onRequest: [app.authenticate, app.requireRole('borrower')] };

  app.get('/health', async (_req, reply) => {
    try {
      db.prepare('SELECT 1').get();
      return { status: 'ok' };
    } catch {
      return reply.code(503).send({ status: 'unavailable' });
    }
  });

  // --- auth (rate limited against brute force)
  const limited = authLimit ? { config: { rateLimit: authLimit } } : {};
  const token = (u) => ({ token: app.jwt.sign(svc.auth.claims(u.id)), user: u });
  app.post('/auth/register', { ...limited, schema: { body: S.registerBody } }, async (req, reply) => {
    reply.code(201);
    return token(svc.auth.register(req.body));
  });
  app.post('/auth/login', { ...limited, schema: { body: S.loginBody } }, async (req) =>
    token(svc.auth.login(req.body)),
  );
  app.get('/auth/me', auth, async (req) => ({ user: svc.auth.me(req.user.id) }));

  const me = (req) => svc.auth.me(req.user.id);

  // --- books
  app.get('/books', { ...auth, schema: { querystring: S.listBooksQuery } }, async (req) => ({
    books: svc.books.list(me(req), req.query),
  }));
  app.get('/books/:id', { ...auth, schema: { params: S.idParams } }, async (req) => ({
    book: svc.books.get(req.params.id, me(req)),
  }));
  app.post('/books', { ...owner, schema: { body: S.createBookBody } }, async (req, reply) => {
    reply.code(201);
    return { book: svc.books.create(req.body) };
  });
  app.patch(
    '/books/:id',
    { ...owner, schema: { params: S.idParams, body: S.updateBookBody } },
    async (req) => ({
      book: svc.books.update(req.params.id, req.body),
    }),
  );
  app.delete('/books/:id', { ...owner, schema: { params: S.idParams } }, async (req) =>
    svc.books.remove(req.params.id),
  );
  // --- Open Library proxy (owner searches, then adds the chosen result via POST /books)
  app.get('/catalog/search', { ...owner, schema: { querystring: S.catalogQuery } }, async (req) =>
    svc.openLibrary.search(req.query.q, req.query.limit),
  );

  // --- favorites
  app.get('/favorites', auth, async (req) => ({ books: svc.books.favorites(req.user.id) }));
  app.put('/favorites/:id', { ...auth, schema: { params: S.idParams } }, async (req, reply) => {
    svc.books.addFavorite(req.user.id, req.params.id);
    reply.code(204);
  });
  app.delete('/favorites/:id', { ...auth, schema: { params: S.idParams } }, async (req, reply) => {
    svc.books.removeFavorite(req.user.id, req.params.id);
    reply.code(204);
  });

  // --- orders
  app.get('/orders', { ...auth, schema: { querystring: S.ordersListQuery } }, async (req) => ({
    orders: svc.orders.list(me(req), req.query),
  }));
  app.get('/orders/:id', { ...auth, schema: { params: S.idParams } }, async (req) => ({
    order: svc.orders.get(me(req), req.params.id),
  }));
  app.post('/orders', { ...borrower, schema: { body: S.placeOrderBody } }, async (req, reply) => {
    reply.code(201);
    return { order: svc.orders.place(me(req), req.body) };
  });
  app.patch(
    '/orders/:id/status',
    { ...auth, schema: { params: S.idParams, body: S.statusBody } },
    async (req) => ({
      order: svc.orders.setStatus(me(req), req.params.id, req.body.status),
    }),
  );
  app.patch(
    '/orders/:id/paid',
    { ...owner, schema: { params: S.idParams, body: S.paidBody } },
    async (req) => ({
      order: svc.orders.setPaid(req.params.id, req.body.paid),
    }),
  );

  // --- owner: user management and custom notices
  app.get('/users', owner, async () => ({ users: svc.admin.list() }));
  app.patch(
    '/users/:id',
    { ...owner, schema: { params: S.idParams, body: S.updateUserBody } },
    async (req) => ({ user: svc.admin.update(me(req), req.params.id, req.body) }),
  );
  app.post('/notices', { ...owner, schema: { body: S.noticeBody } }, async (req, reply) => {
    reply.code(201);
    return svc.admin.notify(req.body);
  });

  // --- notifications & reports
  app.get('/notifications', auth, async (req) => ({ notifications: svc.notifications.list(me(req)) }));
  app.get('/reports/summary', { ...auth, schema: { querystring: S.reportQuery } }, async (req) => ({
    report: svc.reports.summary(me(req), req.query.days),
  }));
}
