import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteObject,
  getBytes,
  ref,
  uploadBytes,
  type FirebaseStorage,
} from 'firebase/storage';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';

import { createEnvironment, OWNER, signedIn } from './setup';

const XLSX =
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const bytes = new Uint8Array([0x50, 0x4b, 0x03, 0x04]); // "PK.." zip header
const imported = `users/${OWNER.uid}/timesheets/2026-11/imported/1-sheet.xlsx`;
const exported = `users/${OWNER.uid}/timesheets/2026-11/exported/1-sheet.xlsx`;

let env: RulesTestEnvironment;

beforeAll(async () => {
  env = await createEnvironment();
});
beforeEach(() => env.clearStorage());
afterAll(() => env.cleanup());

const upload = (
  storage: FirebaseStorage,
  path: string,
  { contentType = XLSX, data = bytes }: { contentType?: string; data?: Uint8Array } = {},
) => uploadBytes(ref(storage, path), data, { contentType });

/** Puts a file in place as the export function would (bypassing rules). */
const seed = (path: string) =>
  env.withSecurityRulesDisabled((context) =>
    upload(context.storage(), path).then(() => undefined),
  );

describe('Storage rules', () => {
  it('lets the owner upload and read an imported timesheet', async () => {
    const storage = signedIn(env).storage();

    await assertSucceeds(upload(storage, imported));
    await assertSucceeds(getBytes(ref(storage, imported)));
  });

  it('keeps imported files immutable: no overwrite, no delete', async () => {
    await seed(imported);
    const storage = signedIn(env).storage();

    await assertFails(upload(storage, imported));
    await assertFails(deleteObject(ref(storage, imported)));
  });

  it('only accepts xlsx files under 10 MB in a yyyy-MM folder', async () => {
    const storage = signedIn(env).storage();

    await assertFails(upload(storage, imported, { contentType: 'text/csv' }));
    await assertFails(
      upload(storage, imported, { data: new Uint8Array(10 * 1024 * 1024) }),
    );
    await assertFails(
      upload(storage, `users/${OWNER.uid}/timesheets/2026-13/imported/x.xlsx`),
    );
    await assertFails(
      upload(storage, `users/${OWNER.uid}/timesheets/latest/imported/x.xlsx`),
    );
  });

  it('lets the owner read exports but never write them', async () => {
    await seed(exported);
    const storage = signedIn(env).storage();

    await assertSucceeds(getBytes(ref(storage, exported)));
    await assertFails(upload(storage, exported));
    await assertFails(deleteObject(ref(storage, exported)));
  });

  it('denies other accounts (even with the owner email), unverified email and signed-out visitors', async () => {
    await seed(imported);

    for (const context of [
      signedIn(env, { uid: 'intruder', email: 'intruder@example.com' }),
      signedIn(env, { uid: 'impostor' }),
      signedIn(env, { verified: false }),
      env.unauthenticatedContext(),
    ]) {
      await assertFails(getBytes(ref(context.storage(), imported)));
    }
  });

  describe('receipts', () => {
    const receipt = `users/${OWNER.uid}/receipts/exp-1/20260301T120000-ticket.pdf`;
    const PDF = { contentType: 'application/pdf' };

    it('lets the owner upload, read and delete a receipt', async () => {
      const storage = signedIn(env).storage();

      await assertSucceeds(upload(storage, receipt, PDF));
      await assertSucceeds(getBytes(ref(storage, receipt)));
      await assertSucceeds(deleteObject(ref(storage, receipt)));
    });

    it('accepts PDFs and images under 10 MB, without overwriting', async () => {
      const storage = signedIn(env).storage();
      const photo = `users/${OWNER.uid}/receipts/exp-1/photo.jpg`;

      await assertSucceeds(upload(storage, photo, { contentType: 'image/jpeg' }));
      await assertFails(upload(storage, photo, { contentType: 'image/jpeg' }));
      await assertFails(upload(storage, receipt, { contentType: 'text/html' }));
      await assertFails(upload(storage, receipt, { contentType: XLSX }));
      await assertFails(
        upload(storage, receipt, {
          ...PDF,
          data: new Uint8Array(10 * 1024 * 1024),
        }),
      );
    });

    it('denies anyone else', async () => {
      await env.withSecurityRulesDisabled((context) =>
        upload(context.storage(), receipt, PDF).then(() => undefined),
      );

      for (const context of [
        signedIn(env, { uid: 'intruder', email: 'intruder@example.com' }),
        signedIn(env, { verified: false }),
        env.unauthenticatedContext(),
      ]) {
        await assertFails(getBytes(ref(context.storage(), receipt)));
        await assertFails(deleteObject(ref(context.storage(), receipt)));
      }
      await assertFails(
        upload(
          signedIn(env, { uid: 'intruder', email: 'intruder@example.com' }).storage(),
          `users/intruder/receipts/exp-1/x.pdf`,
          PDF,
        ),
      );
    });
  });

  it('denies paths outside the timesheet folders', async () => {
    const storage = signedIn(env).storage();

    await assertFails(upload(storage, `users/${OWNER.uid}/notes/x.xlsx`));
    await assertFails(upload(storage, 'templates/openvalue.xlsx'));
  });
});
