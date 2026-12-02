import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import {
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';

/**
 * Rules rendered by `npm test` with ALLOWED_UID=owner-uid and
 * ALLOWED_EMAIL=owner@example.com.
 */
const rendered = (file: string) =>
  readFileSync(join(__dirname, '..', '..', 'build', 'firebase', file), 'utf8');

export const OWNER = { uid: 'owner-uid', email: 'owner@example.com' };

export async function createEnvironment(): Promise<RulesTestEnvironment> {
  return initializeTestEnvironment({
    projectId: 'demo-tempo',
    firestore: { rules: rendered('firestore.rules') },
    storage: { rules: rendered('storage.rules') },
  });
}

/** A signed-in user; defaults to the allowed owner with a verified email. */
export function signedIn(
  env: RulesTestEnvironment,
  {
    uid = OWNER.uid,
    email = OWNER.email,
    verified = true,
  }: { uid?: string; email?: string; verified?: boolean } = {},
) {
  return env.authenticatedContext(uid, {
    email,
    email_verified: verified,
  });
}
