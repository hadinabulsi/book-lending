// Central configuration, read once from environment variables (see .env.example).
import { fileURLToPath } from 'node:url';

const DEV_SECRET = 'dev-only-secret-change-me-dev-only-secret';

const int = (e, name, fallback) => {
  const v = e[name];
  if (v === undefined || v === '') return fallback;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) throw new Error(`${name} must be a non-negative integer`);
  return n;
};

/** Builds a validated config object. Throws on unsafe production settings. */
export function loadConfig(e = process.env) {
  const nodeEnv = e.NODE_ENV;
  if (nodeEnv && !['development', 'test', 'production'].includes(nodeEnv)) {
    throw new Error(`NODE_ENV must be one of development, test, production (got "${nodeEnv}")`);
  }
  const prod = nodeEnv === 'production';
  const jwtSecret = e.JWT_SECRET || DEV_SECRET;
  if (prod && (!e.JWT_SECRET || e.JWT_SECRET.length < 32)) {
    throw new Error('JWT_SECRET must be set to a random string of at least 32 characters in production');
  }
  const corsOrigins = (e.CORS_ORIGIN || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  if (prod && corsOrigins.length === 0) {
    throw new Error('CORS_ORIGIN must list the allowed origins in production (comma separated)');
  }
  if (prod && !e.OWNER_INVITE_CODE) {
    throw new Error('OWNER_INVITE_CODE must be set in production, or no owner can be created');
  }
  return {
    isProd: prod,
    port: int(e, 'PORT', 3000),
    host: e.HOST || '127.0.0.1',
    dbPath: e.DB_PATH || fileURLToPath(new URL('../data/library.db', import.meta.url)),
    jwtSecret,
    jwtExpiresIn: e.JWT_EXPIRES_IN || '7d',
    // Empty list = any origin (development only; production requires a list).
    corsOrigins,
    trustProxy: e.TRUST_PROXY === '1' || e.TRUST_PROXY === 'true',
    // Owner sign-up is locked once an owner exists; this code lets someone create another owner.
    ownerInviteCode: e.OWNER_INVITE_CODE || '',
    seedDemo: !prod && e.SEED_DEMO !== 'false',
    authRateMax: int(e, 'AUTH_RATE_MAX', 10), // login/register attempts per window per IP
    authRateWindowMs: int(e, 'AUTH_RATE_WINDOW_MS', 60_000),
    // Open Library asks API clients to identify themselves with a User-Agent.
    openLibraryUserAgent:
      'BookLendingStudentProject/1.0' + (e.OPENLIBRARY_CONTACT ? ` (${e.OPENLIBRARY_CONTACT})` : ''),
    openLibraryTtlMs: int(e, 'OPENLIBRARY_TTL_MS', 6 * 60 * 60 * 1000),
  };
}

export const config = loadConfig();
