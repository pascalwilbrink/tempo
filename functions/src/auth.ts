import { HttpsError } from 'firebase-functions/v2/https';

/** The parts of a callable request's auth that the check needs. */
export interface CallerAuth {
  uid: string;
  token: { email?: string; email_verified?: boolean };
}

/**
 * Returns the caller's uid when they are the allowed account with a
 * verified email; throws an HttpsError otherwise. Mirrors the Firestore and
 * Storage rules, so functions enforce the same access as the app.
 */
export function requireOwner(
  auth: CallerAuth | undefined,
  allowedEmail: string,
): string {
  if (!auth) {
    throw new HttpsError('unauthenticated', 'Sign in to use Tempo.');
  }
  const allowed = allowedEmail.trim().toLowerCase();
  const email = auth.token.email?.trim().toLowerCase();
  if (!allowed || email !== allowed || auth.token.email_verified !== true) {
    throw new HttpsError(
      'permission-denied',
      'This account is not allowed to use Tempo.',
    );
  }
  return auth.uid;
}
