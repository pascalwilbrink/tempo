import { HttpsError } from 'firebase-functions/v2/https';

/** The parts of a callable request's auth that the check needs. */
export interface CallerAuth {
  uid: string;
  token: { email?: string; email_verified?: boolean };
}

/** The account allowed to use Tempo. */
export interface AllowedAccount {
  uid: string;
  email: string;
}

/**
 * Returns the caller's uid when they are the allowed account (matching UID
 * and email, verified); throws an HttpsError otherwise. Mirrors the
 * Firestore and Storage rules, so functions enforce the same access.
 */
export function requireOwner(
  auth: CallerAuth | undefined,
  allowed: AllowedAccount,
): string {
  if (!auth) {
    throw new HttpsError('unauthenticated', 'Sign in to use Tempo.');
  }
  const allowedUid = allowed.uid.trim();
  const allowedEmail = allowed.email.trim().toLowerCase();
  const email = auth.token.email?.trim().toLowerCase();
  if (
    !allowedUid ||
    !allowedEmail ||
    auth.uid !== allowedUid ||
    email !== allowedEmail ||
    auth.token.email_verified !== true
  ) {
    throw new HttpsError(
      'permission-denied',
      'This account is not allowed to use Tempo.',
    );
  }
  return auth.uid;
}
