// Renders firestore.rules and storage.rules with the allowed account's
// email, into build/firebase/ (gitignored), which firebase.json points to.
//
//   ALLOWED_EMAIL=you@example.com node firebase/scripts/render-rules.mjs
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const email = (process.env.ALLOWED_EMAIL ?? '').trim().toLowerCase();
if (!/^[^@\s'\\]+@[^@\s'\\]+\.[^@\s'\\]+$/.test(email)) {
  console.error('Set ALLOWED_EMAIL to the account that may use Tempo.');
  process.exit(1);
}

const here = dirname(fileURLToPath(import.meta.url));
const source = join(here, '..');
const target = join(source, '..', 'build', 'firebase');
mkdirSync(target, { recursive: true });
for (const file of ['firestore.rules', 'storage.rules']) {
  const rendered = readFileSync(join(source, file), 'utf8').replaceAll(
    '__ALLOWED_EMAIL__',
    email,
  );
  writeFileSync(join(target, file), rendered);
}
console.log(`Rendered rules into ${target}`);
