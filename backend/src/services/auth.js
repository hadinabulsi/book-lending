import { conflict, forbidden, unauthorized } from '../lib/errors.js';
import { DUMMY_HASH, hashPassword, pvOf, verifyPassword } from '../lib/password.js';
import { publicUser } from '../repositories/users.js';

/**
 * Owner sign-up always needs the invite code from OWNER_INVITE_CODE (set by whoever runs
 * the server), so an empty production database cannot be claimed by the first stranger.
 * Readers sign up freely.
 */
export function authService({ users }, { ownerInviteCode = '' } = {}) {
  return {
    register({ name, phone, password, role, inviteCode }) {
      if (role === 'owner' && (!ownerInviteCode || inviteCode !== ownerInviteCode))
        throw forbidden('Owner accounts are by invitation only', 'owner_signup_locked');
      if (users.byPhone(phone)) throw conflict('Phone already registered', 'phone_taken');
      const u = users.create({ name: name.trim(), phone, passwordHash: hashPassword(password), role });
      return publicUser(u);
    },
    login({ phone, password }) {
      const u = users.byPhone(phone);
      const ok = verifyPassword(password, u ? u.passwordHash : DUMMY_HASH);
      if (!u || !ok) throw unauthorized('Wrong phone or password');
      if (!u.active) throw forbidden('This account is disabled', 'account_disabled');
      return publicUser(u);
    },
    /** Claims for the signed token: id, role and the password fingerprint. */
    claims(id) {
      const u = users.byId(id);
      return { id: u.id, role: u.role, pv: pvOf(u.passwordHash) };
    },
    me(id) {
      const u = users.byId(id);
      if (!u || !u.active) throw unauthorized();
      return publicUser(u);
    },
  };
}
