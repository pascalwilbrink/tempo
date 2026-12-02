import { initializeApp } from 'firebase-admin/app';
import { setGlobalOptions } from 'firebase-functions/v2';

import { functionsServiceAccount, REGION } from './config';

initializeApp();
setGlobalOptions({
  region: REGION,
  maxInstances: 2,
  serviceAccount: functionsServiceAccount,
});

// Functions are exported from here. The timesheet export
// (`generateTimesheet`) is added in the next step; until then this
// codebase deploys nothing.
export {};
