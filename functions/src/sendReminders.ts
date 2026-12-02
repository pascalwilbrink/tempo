import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { logger } from 'firebase-functions/v2';
import { onSchedule } from 'firebase-functions/v2/scheduler';

import { allowedUid, appUrl, timeZone } from './config';
import {
  buildDailyReminder,
  localClock,
  parseReminderSettings,
} from './reminder/daily';
import { localDateKey } from './timesheet/days';

/** FCM errors meaning the device is gone; its record is removed. */
const GONE = new Set([
  'messaging/installation-id-not-registered',
  'messaging/registration-token-not-registered',
]);

/**
 * The end-of-day push. Runs every 15 minutes; once it is past the user's
 * reminder time (Settings → Reminders) on a working day that is not a public
 * holiday, it pushes to every registered device (`users/{uid}/devices`) if
 * nothing is logged today, or, on the month's last workday, if no timesheet
 * was generated yet. At most once a day (`preferences/reminderState`).
 */
export const sendReminders = onSchedule(
  { schedule: 'every 15 minutes', retryCount: 0, timeoutSeconds: 60 },
  async () => {
    const uid = allowedUid.value();
    if (!uid) return;
    const db = getFirestore();
    const user = db.collection('users').doc(uid);
    const preferences = user.collection('preferences');

    const settings = parseReminderSettings(
      (await preferences.doc('settings').get()).data(),
    );
    if (!settings.enabled) return;
    const zone = timeZone.value();
    const now = new Date();
    const today = localClock(now, zone);
    if (today.minute < settings.minute) return;

    const stateRef = preferences.doc('reminderState');
    const state = await stateRef.get();
    if (state.get('lastSentDate') === today.dateKey) return;

    const devices = await user.collection('devices').get();
    if (devices.empty) return;

    const month = today.dateKey.slice(0, 7);
    const [holidays, leave, entries, files] = await Promise.all([
      user.collection('publicHolidays').where('year', '==', today.year).get(),
      user.collection('leaveDays').doc(today.dateKey).get(),
      user
        .collection('timeEntries')
        .where('startedAt', '>=', Timestamp.fromMillis(now.getTime() - 36 * 3_600_000))
        .where('startedAt', '<=', Timestamp.fromDate(now))
        .get(),
      user.collection('timesheetFiles').where('month', '==', month).get(),
    ]);

    const message = buildDailyReminder({
      today,
      workingDays: settings.workingDays,
      holidays: new Set(holidays.docs.map((doc) => doc.id)),
      // Bookings without hours (from before leave was kept in hours) are
      // full days.
      onLeave:
        leave.exists &&
        ((leave.get('hours') as number | undefined) ?? settings.hoursPerDay) >=
          settings.hoursPerDay,
      loggedToday: entries.docs.some(
        (doc) =>
          localDateKey((doc.get('startedAt') as Timestamp).toDate(), zone) ===
          today.dateKey,
      ),
      timesheetGenerated: files.docs.some((doc) => doc.get('kind') === 'exported'),
    });
    if (!message) return;

    const link = `${appUrl.value().replace(/\/?$/, '/')}#${message.route}`;
    const fids = devices.docs.map((doc) => doc.id);
    const result = await getMessaging().sendEach(
      fids.map((fid) => ({
        fid,
        notification: { title: message.title, body: message.body },
        data: { route: message.route },
        android: { notification: { tag: 'tempo-daily-reminder' } },
        webpush: {
          fcmOptions: { link },
          notification: { tag: 'tempo-daily-reminder' },
        },
      })),
    );

    const gone = result.responses.flatMap((response, index) =>
      !response.success && GONE.has(response.error?.code ?? '') ? [fids[index]] : [],
    );
    await Promise.all(gone.map((fid) => user.collection('devices').doc(fid).delete()));
    for (const [index, response] of result.responses.entries()) {
      if (!response.success && !GONE.has(response.error?.code ?? '')) {
        logger.warn('Reminder push failed', { device: index, error: response.error });
      }
    }
    if (result.successCount > 0) {
      await stateRef.set(
        { lastSentDate: today.dateKey, updatedAt: Timestamp.fromDate(now) },
        { merge: true },
      );
    }
    logger.info('Sent the daily reminder', {
      sent: result.successCount,
      removed: gone.length,
    });
  },
);
