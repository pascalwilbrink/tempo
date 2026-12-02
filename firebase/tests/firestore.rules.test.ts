import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc } from 'firebase/firestore';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';

import { createEnvironment, OWNER, signedIn } from './setup';

let env: RulesTestEnvironment;

beforeAll(async () => {
  env = await createEnvironment();
});
beforeEach(() => env.clearFirestore());
afterAll(() => env.cleanup());

const entry = { assignmentId: 'a1', type: 'worked' };

describe('Firestore rules', () => {
  it('lets the owner read and write their own data', async () => {
    const db = signedIn(env).firestore();
    const ref = doc(db, `users/${OWNER.uid}/timeEntries/e1`);

    await assertSucceeds(setDoc(ref, entry));
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(deleteDoc(ref));
    // Any collection or document under the user, including nested ones.
    await assertSucceeds(
      setDoc(doc(db, `users/${OWNER.uid}/preferences/settings`), { a: 1 }),
    );
  });

  it('matches the email case-insensitively', async () => {
    const db = signedIn(env, { email: 'Owner@Example.COM' }).firestore();

    await assertSucceeds(
      getDoc(doc(db, `users/${OWNER.uid}/timeEntries/e1`)),
    );
  });

  it("denies the owner access to another user's folder", async () => {
    const db = signedIn(env).firestore();

    await assertFails(getDoc(doc(db, 'users/someone-else/timeEntries/e1')));
    await assertFails(
      setDoc(doc(db, 'users/someone-else/timeEntries/e1'), entry),
    );
  });

  it('denies any other Google account, even in its own folder', async () => {
    const db = signedIn(env, {
      uid: 'intruder',
      email: 'intruder@example.com',
    }).firestore();

    await assertFails(setDoc(doc(db, 'users/intruder/timeEntries/e1'), entry));
    await assertFails(getDoc(doc(db, `users/${OWNER.uid}/timeEntries/e1`)));
  });

  it('denies a different account that has the owner email', async () => {
    // The UID pin: same verified email, but not the allowed account.
    const db = signedIn(env, { uid: 'impostor' }).firestore();

    await assertFails(setDoc(doc(db, 'users/impostor/timeEntries/e1'), entry));
    await assertFails(getDoc(doc(db, `users/${OWNER.uid}/timeEntries/e1`)));
  });

  it('denies the owner email when it is not verified', async () => {
    const db = signedIn(env, { verified: false }).firestore();

    await assertFails(getDoc(doc(db, `users/${OWNER.uid}/timeEntries/e1`)));
  });

  it('denies signed-out visitors', async () => {
    const db = env.unauthenticatedContext().firestore();

    await assertFails(getDoc(doc(db, `users/${OWNER.uid}/timeEntries/e1`)));
  });

  it('denies everything outside users/{uid}', async () => {
    const db = signedIn(env).firestore();

    await assertFails(setDoc(doc(db, 'config/app'), { open: true }));
    await assertFails(getDoc(doc(db, 'config/app')));
  });
});
