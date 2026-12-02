import { initializeApp } from 'firebase-admin/app';
import { setGlobalOptions } from 'firebase-functions/v2';

import { functionsServiceAccount, REGION } from './config';

initializeApp();
setGlobalOptions({
  region: REGION,
  maxInstances: 2,
  serviceAccount: functionsServiceAccount,
});

export { generateTimesheet } from './generateTimesheet';
export { sendReminders } from './sendReminders';
