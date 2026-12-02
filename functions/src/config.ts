import { defineString } from 'firebase-functions/params';

/** Region close to the user (Netherlands). */
export const REGION = 'europe-west4';

/**
 * The single account allowed to call Tempo's functions. Set at deploy time
 * (functions/.env.<project>, gitignored, or the CLI prompt), so the email
 * isn't committed to this public repository.
 */
export const allowedEmail = defineString('ALLOWED_EMAIL', {
  description: 'Email of the only account allowed to use Tempo.',
});

/**
 * Private bucket holding the xlsx template and signature. Only the
 * functions' service account can read it; the app has no access.
 */
export const templateBucket = defineString('TEMPLATE_BUCKET', {
  default: 'tempo-76169-private',
  description: 'Private bucket with the timesheet template and signature.',
});
