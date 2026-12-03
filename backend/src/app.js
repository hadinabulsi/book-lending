import Fastify from 'fastify';
import cors from '@fastify/cors';
import helmet from '@fastify/helmet';
import rateLimit from '@fastify/rate-limit';
import jwt from '@fastify/jwt';
import { config } from './config.js';
import { openDb } from './db/index.js';
import { pvOf } from './lib/password.js';
import { AppError, forbidden, unauthorized } from './lib/errors.js';
import { usersRepo } from './repositories/users.js';
import { booksRepo } from './repositories/books.js';
import { favoritesRepo } from './repositories/favorites.js';
import { ordersRepo } from './repositories/orders.js';
import { notificationsRepo } from './repositories/notifications.js';
import { cacheRepo } from './repositories/cache.js';
import { authService } from './services/auth.js';
import { booksService } from './services/books.js';
import { ordersService } from './services/orders.js';
import { notificationsService } from './services/notifications.js';
import { adminService } from './services/admin.js';
import { reportsService } from './services/reports.js';
import { openLibraryService } from './services/openLibrary.js';
import { registerRoutes } from './routes/index.js';

/** Builds the app. `overrides` lets tests inject an in-memory DB and a fake fetch. */
export async function buildApp(overrides = {}) {
  const cfg = { ...config, ...overrides.config };
  const db = overrides.db || openDb(cfg.dbPath);
  const app = Fastify({
    // Never log credentials.
    logger: overrides.logger
      ? { level: 'info', redact: ['req.headers.authorization', 'req.body.password'] }
      : false,
    ajv: { customOptions: { removeAdditional: false, coerceTypes: 'array', useDefaults: true } }, // reject unknown fields instead of silently dropping them
    bodyLimit: 100 * 1024, // JSON bodies are small; reject anything bigger
    trustProxy: cfg.trustProxy,
  });

  // CORS: an explicit allow-list in production; any origin only in development.
  await app.register(cors, { origin: cfg.corsOrigins.length ? cfg.corsOrigins : true });
  await app.register(jwt, {
    secret: overrides.jwtSecret || cfg.jwtSecret,
    sign: { expiresIn: cfg.jwtExpiresIn },
  });

  // Security headers (an API returns JSON only, so a strict policy is safe).
  await app.register(helmet, {
    contentSecurityPolicy: { directives: { defaultSrc: ["'none'"], frameAncestors: ["'none'"] } },
    frameguard: { action: 'deny' },
    crossOriginResourcePolicy: { policy: 'cross-origin' }, // the app (another origin) reads our JSON
  });
  app.addHook('onSend', async (_req, reply) => {
    reply.header('Cache-Control', 'no-store');
  });

  // Rate limiting: opt-in per route (login/register), see routes/index.js.
  await app.register(rateLimit, {
    global: false,
    errorResponseBuilder: (_req, ctx) => ({
      statusCode: 429,
      error: 'too_many_requests',
      message: `Too many attempts. Try again in ${Math.ceil(ctx.ttl / 1000)} seconds.`,
    }),
  });

  // Dependency wiring: repositories -> services -> routes
  const repos = {
    users: usersRepo(db),
    books: booksRepo(db),
    favorites: favoritesRepo(db),
    orders: ordersRepo(db),
    notifications: notificationsRepo(db),
    cache: cacheRepo(db),
  };
  const svc = {
    auth: authService(repos, { ownerInviteCode: cfg.ownerInviteCode }),
    admin: adminService(repos),
    books: booksService(repos),
    orders: ordersService({ db, ...repos }),
    notifications: notificationsService(repos),
    reports: reportsService(repos),
    openLibrary: openLibraryService({
      cache: repos.cache,
      userAgent: cfg.openLibraryUserAgent,
      ttlMs: cfg.openLibraryTtlMs,
      fetchImpl: overrides.fetchImpl,
      minGapMs: overrides.minGapMs ?? 400,
    }),
  };

  // Guards
  app.decorate('authenticate', async (req) => {
    try {
      await req.jwtVerify();
    } catch {
      throw unauthorized('Missing or invalid token');
    }
    // A disabled (or deleted) account loses access immediately, even with a valid token.
    const u = repos.users.byId(req.user.id);
    if (!u || !u.active) throw new AppError(401, 'account_disabled', 'Account disabled');
    // A password change ends every older session of that account.
    if (req.user.pv !== pvOf(u.passwordHash)) throw unauthorized('Session expired, log in again');
    req.user.role = u.role; // role changes apply at once
  });
  app.decorate('requireRole', (role) => async (req) => {
    if (req.user.role !== role) throw forbidden(`Requires ${role} role`);
  });

  app.setErrorHandler((err, req, reply) => {
    if (err instanceof AppError)
      return reply.code(err.status).send({ error: err.code, message: err.message });
    if (err.validation) return reply.code(400).send({ error: 'validation', message: err.message });
    if (/UNIQUE constraint/.test(err.message || ''))
      return reply.code(409).send({ error: 'conflict', message: 'Already exists' });
    if (err.statusCode === 429)
      return reply.code(429).send({ error: 'too_many_requests', message: err.message });
    if (err.statusCode && err.statusCode < 500)
      return reply.code(err.statusCode).send({ error: 'bad_request', message: err.message });
    req.log.error(err);
    return reply.code(500).send({ error: 'internal', message: 'Internal server error' });
  });

  registerRoutes(app, svc, {
    db,
    authLimit: cfg.authRateMax ? { max: cfg.authRateMax, timeWindow: cfg.authRateWindowMs } : false,
  });
  app.addHook('onClose', async () => {
    try {
      db.close();
    } catch {
      // already closed
    }
  });
  app.repos = repos;
  app.db = db;
  return app;
}
