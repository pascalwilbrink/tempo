import { describe, expect, it } from 'vitest';

import { requireOwner } from './auth';

const owner = {
  uid: 'owner-uid',
  token: { email: 'owner@example.com', email_verified: true },
};

describe('requireOwner', () => {
  it('returns the uid of the allowed, verified account', () => {
    expect(requireOwner(owner, 'owner@example.com')).toBe('owner-uid');
  });

  it('compares emails case-insensitively', () => {
    expect(
      requireOwner(
        { ...owner, token: { ...owner.token, email: 'Owner@Example.com' } },
        ' OWNER@example.com ',
      ),
    ).toBe('owner-uid');
  });

  it('rejects signed-out callers', () => {
    expect(() => requireOwner(undefined, 'owner@example.com')).toThrow(
      expect.objectContaining({ code: 'unauthenticated' }),
    );
  });

  it('rejects other accounts and unverified emails', () => {
    const denied = expect.objectContaining({ code: 'permission-denied' });
    expect(() =>
      requireOwner(
        { uid: 'x', token: { email: 'other@example.com', email_verified: true } },
        'owner@example.com',
      ),
    ).toThrow(denied);
    expect(() =>
      requireOwner(
        { ...owner, token: { ...owner.token, email_verified: false } },
        'owner@example.com',
      ),
    ).toThrow(denied);
    expect(() =>
      requireOwner({ ...owner, token: {} }, 'owner@example.com'),
    ).toThrow(denied);
  });

  it('fails closed when no allowed email is configured', () => {
    expect(() => requireOwner(owner, '')).toThrow(
      expect.objectContaining({ code: 'permission-denied' }),
    );
  });
});
