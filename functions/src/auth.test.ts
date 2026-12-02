import { describe, expect, it } from 'vitest';

import { requireOwner } from './auth';

const allowed = { uid: 'owner-uid', email: 'owner@example.com' };
const owner = {
  uid: 'owner-uid',
  token: { email: 'owner@example.com', email_verified: true },
};
const denied = expect.objectContaining({ code: 'permission-denied' });

describe('requireOwner', () => {
  it('returns the uid of the allowed, verified account', () => {
    expect(requireOwner(owner, allowed)).toBe('owner-uid');
  });

  it('compares emails case-insensitively', () => {
    expect(
      requireOwner(
        { ...owner, token: { ...owner.token, email: 'Owner@Example.com' } },
        { ...allowed, email: ' OWNER@example.com ' },
      ),
    ).toBe('owner-uid');
  });

  it('rejects signed-out callers', () => {
    expect(() => requireOwner(undefined, allowed)).toThrow(
      expect.objectContaining({ code: 'unauthenticated' }),
    );
  });

  it('rejects another account, even with the allowed email', () => {
    expect(() => requireOwner({ ...owner, uid: 'impostor' }, allowed)).toThrow(
      denied,
    );
    expect(() =>
      requireOwner(
        { uid: 'x', token: { email: 'other@example.com', email_verified: true } },
        allowed,
      ),
    ).toThrow(denied);
  });

  it('rejects unverified or missing emails', () => {
    expect(() =>
      requireOwner(
        { ...owner, token: { ...owner.token, email_verified: false } },
        allowed,
      ),
    ).toThrow(denied);
    expect(() => requireOwner({ ...owner, token: {} }, allowed)).toThrow(denied);
  });

  it('fails closed when the allowed account is not configured', () => {
    expect(() => requireOwner(owner, { uid: '', email: allowed.email })).toThrow(
      denied,
    );
    expect(() => requireOwner(owner, { uid: allowed.uid, email: '' })).toThrow(
      denied,
    );
  });
});
