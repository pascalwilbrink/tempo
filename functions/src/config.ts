import { defineString } from 'firebase-functions/params';

/** Region close to the user (Netherlands). */
export const REGION = 'europe-west4';

/**
 * Dedicated runtime service account with only what the functions need
 * (template bucket read, Firestore, export uploads); created by
 * scripts/setup-private-bucket.sh. Used instead of the default compute
 * service account, which has the broad Editor role.
 */
export const functionsServiceAccount = defineString(
  'FUNCTIONS_SERVICE_ACCOUNT',
  {
    default: 'tempo-functions@tempo-76169.iam.gserviceaccount.com',
    description: 'Runtime service account for Tempo functions.',
  },
);

/**
 * The single account allowed to call Tempo's functions, pinned by UID and
 * email like the security rules. Set at deploy time
 * (functions/.env.<project>, gitignored, or the CLI prompt), so neither is
 * committed to this public repository.
 */
export const allowedUid = defineString('ALLOWED_UID', {
  description: 'Firebase Auth UID of the only account allowed to use Tempo.',
});

export const allowedEmail = defineString('ALLOWED_EMAIL', {
  description: 'Email of the only account allowed to use Tempo.',
});

/**
 * Private bucket holding the xlsx template (logo and signature embedded).
 * Only the functions' service account can read it; the app has no access.
 */
export const templateBucket = defineString('TEMPLATE_BUCKET', {
  default: 'tempo-76169-private',
  description: 'Private bucket with the timesheet template.',
});
