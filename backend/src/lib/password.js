import { scryptSync, randomBytes, timingSafeEqual } from 'node:crypto';

/** Fingerprint of the stored hash, put in the token so a password change ends old sessions. */
export const pvOf = (stored) => stored.slice(-12);

/** Compared against when the phone is unknown, so login takes the same time either way. */
export const DUMMY_HASH = `${'00'.repeat(16)}:${'00'.repeat(32)}`;

export function hashPassword(pw) {
  const salt = randomBytes(16);
  const key = scryptSync(pw, salt, 32);
  return `${salt.toString('hex')}:${key.toString('hex')}`;
}
export function verifyPassword(pw, stored) {
  const [s, k] = stored.split(':');
  const key = scryptSync(pw, Buffer.from(s, 'hex'), 32);
  return timingSafeEqual(key, Buffer.from(k, 'hex'));
}
