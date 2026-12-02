import type { Message } from 'firebase-admin/messaging';

import type { ReminderMessage } from './daily';

/**
 * The FCM message for one device.
 *
 * Android gets a data-only message: the app builds the notification itself
 * (`AndroidNotifications`), with the logo and action buttons ("Open
 * Tempo", and "Default hours" when [ReminderMessage.defaultHours]). Web
 * gets a notification message, shown by the service worker, opening
 * [link].
 */
export function pushMessage(options: {
  fid: string;
  platform: unknown;
  message: ReminderMessage;
  /** One notification per kind (a newer one replaces it). */
  kind: 'daily' | 'expense';
  link: string;
}): Message {
  const { fid, message, kind } = options;
  const tag = `tempo-${kind}-reminder`;
  if (options.platform === 'android') {
    return {
      fid,
      data: {
        title: message.title,
        body: message.body,
        route: message.route,
        kind,
        defaultHours: message.defaultHours ? 'true' : 'false',
      },
      // Data messages wake the app only with high priority.
      android: { priority: 'high' },
    };
  }
  return {
    fid,
    notification: { title: message.title, body: message.body },
    data: { route: message.route },
    android: { notification: { tag } },
    webpush: { fcmOptions: { link: options.link }, notification: { tag } },
  };
}
