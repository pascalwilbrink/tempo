import { createHash } from 'node:crypto';

import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import type { Firestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { logger } from 'firebase-functions/v2';

import { requireOwner } from './auth';
import {
  allowedEmail,
  allowedUid,
  templateBucket,
  templatePath,
  timeZone,
} from './config';
import {
  buildTimesheetMonth,
  dateKey,
  entryType,
  type ExportEntry,
  type ExportHoliday,
  type ExportLeaveDay,
} from './timesheet/days';
import { fillOpenValueTemplate } from './timesheet/openvalue';
import {
  exportFileName,
  parseGenerateRequest,
  timestampSlug,
  type GenerateTimesheetRequest,
} from './timesheet/request';
import { XlsxError } from './timesheet/xlsx';

const XLSX_TYPE =
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

export interface GenerateTimesheetResult {
  fileId: string;
  fileName: string;
  storagePath: string;
}

/**
 * Fills the private OpenValue template with a month of hours for one
 * assignment, stores it under `users/{uid}/timesheets/{yyyy-MM}/exported/`
 * and records it in `timesheetFiles` (earlier exports of the month become
 * `superseded`). The app downloads it from Storage; the template itself
 * never leaves the functions. Requires App Check besides the owner check.
 */
export const generateTimesheet = onCall(
  // App Check: only Tempo's web app (reCAPTCHA Enterprise) may call this.
  { memory: '512MiB', timeoutSeconds: 60, enforceAppCheck: true },
  async (request): Promise<GenerateTimesheetResult> => {
    const uid = requireOwner(request.auth, {
      uid: allowedUid.value(),
      email: allowedEmail.value(),
    });
    const input = parseGenerateRequest(request.data);
    const db = getFirestore();
    const user = db.collection('users').doc(uid);

    const data = await loadMonth(db, uid, input);
    const month = buildTimesheetMonth({
      ...input,
      ...data,
      timeZone: timeZone.value(),
    });

    const [template] = await getStorage()
      .bucket(templateBucket.value())
      .file(templatePath.value())
      .download()
      .catch((error: unknown) => {
        logger.error('Could not read the timesheet template', error);
        throw new HttpsError(
          'failed-precondition',
          'The timesheet template is not available.',
        );
      });

    let bytes: Uint8Array;
    try {
      bytes = fillOpenValueTemplate(template, month, {
        clientName: data.clientName,
        projectName: data.projectName,
        professionalName: request.auth?.token.name as string | undefined,
      });
    } catch (error) {
      if (error instanceof XlsxError) {
        throw new HttpsError('failed-precondition', `Template: ${error.message}`);
      }
      throw error;
    }

    const now = new Date();
    const fileName = exportFileName(input.monthKey, data.clientName);
    const storagePath =
      `users/${uid}/timesheets/${input.monthKey}/exported/` +
      `${timestampSlug(now)}-${fileName.replace(/ /g, '_')}`;
    await getStorage()
      .bucket()
      .file(storagePath)
      .save(Buffer.from(bytes), {
        resumable: false,
        contentType: XLSX_TYPE,
        metadata: { contentDisposition: `attachment; filename="${fileName}"` },
      });

    const files = user.collection('timesheetFiles');
    const fileRef = files.doc();
    const timestamp = Timestamp.fromDate(now);
    const earlier = await files.where('month', '==', input.monthKey).get();
    const batch = db.batch();
    batch.set(fileRef, {
      kind: 'exported',
      status: 'active',
      month: input.monthKey,
      fileName,
      storagePath,
      size: bytes.length,
      sha256: createHash('sha256').update(bytes).digest('hex'),
      assignmentId: input.assignmentId,
      entryCount: month.entryCount,
      createdAt: timestamp,
      updatedAt: timestamp,
    });
    for (const doc of earlier.docs) {
      const file = doc.data();
      if (file.kind !== 'exported' || file.status !== 'active') continue;
      batch.update(doc.ref, {
        status: 'superseded',
        supersededBy: fileRef.id,
        supersededAt: timestamp,
        updatedAt: timestamp,
      });
    }
    await batch.commit();

    return { fileId: fileRef.id, fileName, storagePath };
  },
);

async function loadMonth(
  db: Firestore,
  uid: string,
  { year, month, assignmentId }: GenerateTimesheetRequest,
) {
  const user = db.collection('users').doc(uid);
  const assignment = await user.collection('assignments').doc(assignmentId).get();
  if (!assignment.exists) {
    throw new HttpsError('not-found', 'Assignment not found.');
  }
  const projectId = assignment.get('projectId') as string | undefined;
  const project = projectId
    ? await user.collection('projects').doc(projectId).get()
    : undefined;
  const clientId = project?.get('clientId') as string | undefined;
  const client = clientId
    ? await user.collection('clients').doc(clientId).get()
    : undefined;

  // A day of margin on both sides: entries are put on their local date.
  const from = new Date(Date.UTC(year, month - 1, 1) - 86_400_000);
  const to = new Date(Date.UTC(year, month, 1) + 86_400_000);
  const [entries, leave, holidays, settings] = await Promise.all([
    user
      .collection('timeEntries')
      .where('startedAt', '>=', Timestamp.fromDate(from))
      .where('startedAt', '<', Timestamp.fromDate(to))
      .get(),
    user.collection('leaveDays').where('year', '==', year).get(),
    user.collection('publicHolidays').where('year', '==', year).get(),
    user.collection('preferences').doc('settings').get(),
  ]);

  const prefix = dateKey(year, month, 1).slice(0, 8);
  const hoursPerDay = (settings.get('hoursPerDay') as number | undefined) ?? 8;
  return {
    clientName: client?.get('name') as string | undefined,
    projectName: project?.get('name') as string | undefined,
    entries: entries.docs.map(
      (doc): ExportEntry => ({
        assignmentId: doc.get('assignmentId') as string,
        startedAt: (doc.get('startedAt') as Timestamp).toDate(),
        endedAt: (doc.get('endedAt') as Timestamp | null)?.toDate() ?? null,
        type: entryType(doc.get('type')),
        description: doc.get('description') as string | null,
      }),
    ),
    // Document ids are the local dates (yyyy-MM-dd).
    leaveDays: leave.docs
      .filter((doc) => doc.id.startsWith(prefix))
      .map(
        (doc): ExportLeaveDay => ({
          date: doc.id,
          type: doc.get('type') === 'rnd' ? 'rnd' : 'vacation',
          // Bookings from before leave was kept in hours are full days.
          hours: (doc.get('hours') as number | undefined) ?? hoursPerDay,
          // Imported leave only notes the file it came from.
          note: doc.get('importId') ? null : (doc.get('note') as string | null),
        }),
      ),
    holidays: holidays.docs
      .filter((doc) => doc.id.startsWith(prefix))
      .map(
        (doc): ExportHoliday => ({
          date: doc.id,
          name: doc.get('name') as string | null,
        }),
      ),
    workingDays: (settings.get('workingDays') as number[] | undefined) ?? [
      1, 2, 3, 4, 5,
    ],
    hoursPerDay,
  };
}
