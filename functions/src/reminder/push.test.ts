import { describe, expect, it } from 'vitest';

import { pushMessage } from './push';

const message = {
  title: 'Log today’s hours',
  body: 'Nothing is logged for today yet.',
  route: '/time-tracking',
  defaultHours: true,
};

describe('pushMessage', () => {
  it('sends Android a data message the app turns into a notification', () => {
    expect(
      pushMessage({
        fid: 'phone',
        platform: 'android',
        message,
        kind: 'daily',
        link: 'https://example.com/#/time-tracking',
      }),
    ).toEqual({
      fid: 'phone',
      data: {
        title: 'Log today’s hours',
        body: 'Nothing is logged for today yet.',
        route: '/time-tracking',
        kind: 'daily',
        defaultHours: 'true',
      },
      android: { priority: 'high' },
    });
  });

  it('only offers Default hours when the reminder asks for it', () => {
    const push = pushMessage({
      fid: 'phone',
      platform: 'android',
      message: { title: 'x', body: 'y', route: '/budgets' },
      kind: 'expense',
      link: '',
    });
    expect(push).toMatchObject({ data: { defaultHours: 'false', kind: 'expense' } });
  });

  it('sends browsers a notification message with a link', () => {
    expect(
      pushMessage({
        fid: 'browser',
        platform: 'web',
        message,
        kind: 'daily',
        link: 'https://example.com/#/time-tracking',
      }),
    ).toEqual({
      fid: 'browser',
      notification: {
        title: 'Log today’s hours',
        body: 'Nothing is logged for today yet.',
      },
      data: { route: '/time-tracking' },
      android: { notification: { tag: 'tempo-daily-reminder' } },
      webpush: {
        fcmOptions: { link: 'https://example.com/#/time-tracking' },
        notification: { tag: 'tempo-daily-reminder' },
      },
    });
  });
});
