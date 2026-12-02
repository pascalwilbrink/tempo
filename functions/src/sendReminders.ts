import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import type {
  DocumentReference,
  QuerySnapshot,
} from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { logger } from 'firebase-functions/v2';
import { onSchedule } from 'firebase-functions/v2/scheduler';

import { allowedUid, appUrl, timeZone } from './config';
import {
  decideDailyReminder,
  formatMinute,
  localClock,
  parseReminderSettings,
  type ReminderMessage,
} from './reminder/daily';
import { decideExpenseReminder, isoWeekKey } from './reminder/expenses';
import { localDateKey } from './timesheet/days';

/** FCM errors meaning the device is gone; its record is removed. */
const GONE = new Set([
  'messaging/installation-id-not-registered',
  'messaging/registration-token-not-registered',
]);

/**
 * The reminder pushes. Runs every 15 minutes; once it is past the user's
 * reminder time (Settings → Reminders), on a working day that is not a
 * public holiday, it pushes to every registered device
 * (`users/{uid}/devices`):
 * - daily: if nothing is logged today, or, on the month's last workday, if
 *   no timesheet was generated yet (at most once a day);
 * - weekly: if expenses have a receipt but weren't emailed yet (at most
 *   once a week).
 * `preferences/reminderState` remembers what was sent.
 *
 * Every run logs one line per reminder: "… reminder sent", or "…
 * reminder skipped: <reason>" with the local time, so the logs explain a
 * missing push (`firebase functions:log --only sendReminders`).
 */
export const sendReminders = onSchedule(
  { schedule: 'every 15 minutes', retryCount: 0, timeoutSeconds: 60 },
  async () => {
    const zone = timeZone.value();
    const now = new Date();
    const today = localClock(now, zone);
    const at = { date: today.dateKey, localTime: formatMinute(today.minute) };
    const skipBoth = (reason: string) =>
      logger.info(`Reminders skipped: ${reason}`, at);

    const uid = allowedUid.value();
    if (!uid) return skipBoth('ALLOWED_UID is not set');
    const db = getFirestore();
    const user = db.collection('users').doc(uid);
    const preferences = user.collection('preferences');

    const settingsData = (await preferences.doc('settings').get()).data();
    const settings = parseReminderSettings(settingsData);
    if (!settings.enabled) {
      return skipBoth('the daily reminder is off (Settings → Reminders)');
    }
    if (today.minute < settings.minute) {
      return skipBoth(
        `before the reminder time (${formatMinute(settings.minute)})`,
      );
    }
    const devices = await user.collection('devices').get();
    if (devices.empty) {
      return skipBoth(
        'no devices registered (Settings → Reminders → Push notifications)',
      );
    }

    const stateRef = preferences.doc('reminderState');
    const [state, holidays] = await Promise.all([
      stateRef.get(),
      user.collection('publicHolidays').where('year', '==', today.year).get(),
    ]);
    const holidayKeys = new Set(holidays.docs.map((doc) => doc.id));
    const push = pusher(user, devices, now);

    // Daily: log today's hours / generate the timesheet.
    if (state.get('lastSentDate') === today.dateKey) {
      logger.info('Daily reminder skipped: already sent today', at);
    } else {
      const month = today.dateKey.slice(0, 7);
      const [leave, entries, files] = await Promise.all([
        user.collection('leaveDays').doc(today.dateKey).get(),
        user
          .collection('timeEntries')
          .where(
            'startedAt',
            '>=',
            Timestamp.fromMillis(now.getTime() - 36 * 3_600_000),
          )
          .where('startedAt', '<=', Timestamp.fromDate(now))
          .get(),
        user.collection('timesheetFiles').where('month', '==', month).get(),
      ]);
      const decision = decideDailyReminder({
        today,
        workingDays: settings.workingDays,
        holidays: holidayKeys,
        // Bookings without hours (from before leave was kept in hours) are
        // full days.
        onLeave:
          leave.exists &&
          ((leave.get('hours') as number | undefined) ??
            settings.hoursPerDay) >= settings.hoursPerDay,
        loggedToday: entries.docs.some(
          (doc) =>
            localDateKey((doc.get('startedAt') as Timestamp).toDate(), zone) ===
            today.dateKey,
        ),
        timesheetGenerated: files.docs.some(
          (doc) => doc.get('kind') === 'exported',
        ),
      });
      if ('skip' in decision) {
        logger.info(`Daily reminder skipped: ${decision.skip}`, at);
      } else if (await push('Daily', decision.send, 'tempo-daily-reminder', at)) {
        await stateRef.set(
          { lastSentDate: today.dateKey, updatedAt: Timestamp.fromDate(now) },
          { merge: true },
        );
      }
    }

    // Weekly: expenses with a receipt that weren't emailed.
    const expenses = await user
      .collection('expenses')
      .where('year', 'in', [today.year, today.year - 1])
      .get();
    const expenseDecision = decideExpenseReminder({
      today,
      workingDays: settings.workingDays,
      holidays: holidayKeys,
      lastSentWeek: state.get('lastExpenseReminderWeek') as string | undefined,
      unsentCents: expenses.docs
        .filter((doc) => doc.get('receipt') && !doc.get('emailedAt'))
        .map((doc) => (doc.get('amountCents') as number | undefined) ?? 0),
      expenseEmailSet:
        typeof settingsData?.expenseEmail === 'string' &&
        settingsData.expenseEmail.trim() !== '',
    });
    if ('skip' in expenseDecision) {
      logger.info(`Expense reminder skipped: ${expenseDecision.skip}`, at);
    } else if (
      await push('Expense', expenseDecision.send, 'tempo-expense-reminder', at)
    ) {
      await stateRef.set(
        {
          lastExpenseReminderWeek: isoWeekKey(
            today.year,
            today.month,
            today.day,
          ),
          updatedAt: Timestamp.fromDate(now),
        },
        { merge: true },
      );
    }
  },
);

/**
 * Sends a message to every device; removes devices FCM reports as gone.
 * Returns whether any device got it (otherwise the next run tries again).
 */
function pusher(
  user: DocumentReference,
  devices: QuerySnapshot,
  now: Date,
) {
  const fids = devices.docs.map((doc) => doc.id);
  return async (
    kind: string,
    message: ReminderMessage,
    tag: string,
    at: Record<string, string>,
  ): Promise<boolean> => {
    const link = `${appUrl.value().replace(/\/?$/, '/')}#${message.route}`;
    const result = await getMessaging().sendEach(
      fids.map((fid) => ({
        fid,
        notification: { title: message.title, body: message.body },
        data: { route: message.route },
        android: { notification: { tag } },
        webpush: { fcmOptions: { link }, notification: { tag } },
      })),
    );
    const gone = result.responses.flatMap((response, index) =>
      !response.success && GONE.has(response.error?.code ?? '')
        ? [fids[index]]
        : [],
    );
    await Promise.all(
      gone.map((fid) => user.collection('devices').doc(fid).delete()),
    );
    for (const [index, response] of result.responses.entries()) {
      if (!response.success && !GONE.has(response.error?.code ?? '')) {
        logger.warn(`${kind} reminder push failed`, {
          device: index,
          error: response.error,
        });
      }
    }
    const summary = {
      ...at,
      title: message.title,
      devices: fids.length,
      sent: result.successCount,
      removed: gone.length,
      sentAt: now.toISOString(),
    };
    if (result.successCount > 0) {
      logger.info(`${kind} reminder sent`, summary);
      return true;
    }
    logger.warn(`${kind} reminder reached no device`, summary);
    return false;
  };
}
