# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

Tempo is a single-user, personal time tracker built with Flutter. It targets
**Android** and **Web** (deployed to GitHub Pages under `/tempo/`). Data lives
in **Cloud Firestore**; sign-in is Google via **Firebase Auth**, restricted to
one allow-listed account.

**UI reference:** https://tempo-sage-three.vercel.app/ is the design the
Flutter UI follows. When building or changing screens, match its layout,
spacing, colors and copy.

## Commands

```bash
flutter pub get          # install dependencies
flutter analyze          # static analysis (must pass in CI)
flutter test             # run unit tests
dart format <files>      # format; CI checks only changed .dart files
flutter run -d chrome    # run web locally
flutter build apk        # Android build
```

CI (`.github/workflows/ci.yml`) runs on Flutter 3.44.2 stable: format check of
changed Dart files → `flutter analyze` → `flutter test`. Run all three before
committing.

## Architecture

Feature-first layout under `lib/`:

```
lib/
  main.dart               # Firebase init + ProviderScope
  firebase_options.dart   # FlutterFire generated config (do not hand-edit)
  app/
    tempo_app.dart        # MaterialApp.router, themes
    router.dart           # GoRouter, auth redirect, ShellRoute for main pages
    app_shell.dart        # Sidebar + top bar layout (compact < 850px → drawer)
  core/theme/app_theme.dart
  features/<feature>/
    domain/               # plain immutable models + abstract repository interfaces
    data/                 # Firestore implementations of the repositories
    application/          # Riverpod providers wiring repos and streams
    presentation/         # pages/widgets (ConsumerWidget / ConsumerStatefulWidget)
```

Features: `auth`, `dashboard`, `time_tracking`, `work` (projects + assignments),
`clients`, `templates`, `leave` (vacation + R&D allowances), `timesheets`
(importing external timesheet files), `settings`, `holidays`, `reports`,
`budgets` (yearly budgets and expenses with receipts).

### Domain model

- `Client` (name, description in `notes`, optional `email`, `isArchived`)
  → `Project` (has `clientId`) → `Assignment` (has `projectId`,
  billable flag, optional hourly rate, optional `budgetHours`, archived
  flag) → `TimeEntry` (has
  `assignmentId`, `startedAt`, nullable `endedAt` = running, `TimeEntryType`).
- Time entries are added and edited through one dialog,
  `showTimeEntryDialog` (`time_tracking/presentation/time_entry_dialog.dart`):
  date + hours as in the design. New entries start after the last entry
  that day (or the weekday template's start, else 09:00); edits keep their
  start time. Helpers in `time_tracking/domain/entry_draft.dart`. It is
  opened from the top bar "Add time", Timesheets ("Add entry" and row
  edit), the dashboard's recent entries and the Time tracking page.
  Running entries can't be edited; stop them first.
- `TimeEntryTemplate` (times, type, description, optional `assignmentId`)
  plus per-weekday default templates. `applyTemplateToday`
  (`templates/presentation/apply_template.dart`) logs a template for today
  (asks for an assignment if the template has none); the Templates page
  and the dashboard's "Register today's hours" both use it.
- `UserSettings` (`features/settings/domain/user_settings.dart`): working
  days, hours per day, weekly hours, daily reminder, date format, 12/24-hour
  clock. Read it through `settingsProvider` (defaults while loading); it is
  the single source for hours per day (leave hours, expected hours).
- `PublicHoliday` (`features/holidays/`): per-user holidays, read via
  `publicHolidayDatesProvider(year)`. They are excluded from expected hours
  (`UserSettings.workingDaysInMonth(holidays:)`), skipped when booking leave
  (`datesInRange(excluded:)`) and suppress the reminder. `HolidayCalendar`
  implementations (currently `DutchHolidayCalendar`, Easter-based) suggest
  holidays; register more in `holidayCalendarsProvider`.
- Leave is kept in **hours**. `LeaveAllowance` (per year: vacation, R&D and
  carry-over hours) and `LeaveDay` (one booked date, `LeaveType.vacation` or
  `rnd`, with its `hours`, e.g. 4 for a half day; booking defaults to hours
  per day). Balance math lives in `LeaveBalance.compute`
  (`features/leave/domain/leave_balance.dart`): hours up to today are
  *used*, later hours are *planned*; both reduce *remaining*.
  `hoursFor(vacation)` includes the carry-over. Data saved before the switch
  (allowance `vacationDays`/`rndDays`/`carryOverDays`, leave days without
  `hours`) is read as days × the current hours per day
  (`allowanceFromData`, `watchLeaveDays(hoursPerDay:)`); saving an
  allowance writes hours and removes the day fields.
- `Budget` (`features/budgets/`): name, description, an amount per year in
  euro **cents** (`amounts`, keyed by year; `amountFor(year)` falls back to
  the latest earlier year), `hasLimit` (false for budgets that only group
  expenses, e.g. phone costs reimbursed directly: no remaining / over
  budget, just what was spent; amounts are kept when the limit is turned
  off), archived flag. Balances reset every calendar year, no carry-over. `Expense`: budget, date, `amountCents`, description,
  optional `ExpenseReceipt` (one PDF/image). `BudgetBalance.compute` gives
  spent / remaining / over budget per budget and year. Money is always
  integer cents; `formatEuros` / `parseEuros` (`domain/money.dart`) convert.
  Budgets are managed in Settings → Budgets (`BudgetSettings`, saves
  straight away); expenses on `/budgets` (`BudgetsPage`,
  `showExpenseDialog`). Receipts come from `receiptPickerProvider` (file,
  or the camera on Android) so tests can override it.
- Emailing expenses: after a receipt is attached, `showExpenseDialog` asks
  to send (`showSendExpenseDialog`; also "Send" / "Send again" in a row's
  menu). `ExpenseMailer` sends from the user's own Gmail in the app, not a
  function: `FirebaseGmailSender` re-authenticates the signed-in Google
  account with the `gmail.send` scope to get a short-lived access token
  (memory only, ~50 min) and calls `users/me/messages/send`.
  `ExpenseMail` builds the MIME message (`domain/expense_mail.dart`).
  Authorize first, before any other await: on web the consent popup must
  open from the click. The address is `UserSettings.expenseEmail`
  (Settings → Budgets); sent expenses get `emailedAt`, `emailedTo` and
  `gmailMessageId`. Subject and body come from `ExpenseEmailTemplate`
  (`domain/expense_email_template.dart`): `{{description}}`, `{{amount}}`,
  `{{date}}`, `{{budget}}`, `{{receipt}}` (case-insensitive; unknown ones
  are sent as typed and flagged in the editor). The user's template is
  `UserSettings.expenseEmailSubject` / `expenseEmailBody` (null = default),
  edited in Settings → Budgets with chips, a preview and "Reset to
  default". Needs the Gmail API enabled in the Cloud project and
  the `gmail.send` scope on the OAuth consent screen. Tests override
  `gmailSenderProvider`.
- `TimeEntryType` enum stores snake_case values in Firestore via
  `storageValue` / `fromStorageValue` (unknown values fall back to `worked`).
  Keep these mappings in sync when adding types.

### Timesheet importers

- `TimesheetImporter` (`features/timesheets/domain/timesheet_importer.dart`)
  is the interface: `canImport(bytes)` (never throws) and `import(bytes)`
  returning a format-neutral `ImportedTimesheet` (days with hours per
  `TimeEntryType`, kilometers, description). Failures throw
  `TimesheetImportException`.
- Register implementations in `timesheetImportersProvider`;
  `detectTimesheetImporter` picks the first that recognises a file.
- `OpenValueTimesheetImporter` reads OpenValue "Urenverantwoording" `.xlsx`
  files. It finds cells by their Dutch labels (`Maand`, `Jaar`, `Dag`,
  `Gewerkt`, …), not fixed positions. The `Dag` column holds stale template
  dates, so only the day of month is used; month and year come from
  `Maand`/`Jaar`.
- `XlsxSheet` (`features/timesheets/data/xlsx_sheet_reader.dart`) is a small
  `.xlsx` reader built on `archive` + `xml`; formula cells give cached values.
- `/timesheets` and `/time-tracking` are the same page (`TimesheetsPage`,
  `EntriesPageKind`), as in the design: month stats, search, client filter,
  month CSV export and the entries table. Time tracking adds timer
  controls (`timer_controls.dart`: `startTimer`, `RunningTimerBar`,
  `runningEntryProvider`).
- The Timesheets page (`/timesheets`) lists a month's entries and hosts the
  import wizard (`TimesheetImportDialog`): pick file → review → import.
  `TimesheetImportPlan.build` turns an `ImportedTimesheet` into
  `NewTimeEntry`s on one assignment (types back to back from a start time,
  skipping days that already have entries) and lists PTO days that can be
  booked as vacation, with the day's PTO hours (`leaveHours`). The file picker sits behind
  `timesheetFilePickerProvider` so previews/tests can override it.
- Imports are archived (`TimesheetArchive`,
  `data/firebase_timesheet_archive.dart`): the xlsx is uploaded to Storage
  (`importStoragePath`), then one Firestore batch (`commitImport`) writes a
  `timesheetFiles` record, the entries and leave days, each tagged with that
  record's id as `importId`. Re-importing a month *replaces* its active
  import: only entries/leave days carrying the old `importId` are removed
  (edited ones too, with a warning); entries and leave added by hand are
  kept and their days skipped. The old record becomes `superseded`; its file
  stays downloadable from the Timesheets page's files panel. A SHA-256 of
  the file flags re-importing the identical file.
- Test fixtures live in `test/fixtures/`. The repo is public: anonymise real
  files (names, clients, embedded images such as signatures) before adding.

### Pages

- `/` Dashboard: stat tiles, this-week chart, today's overview, hours
  overview line chart, time distribution donut, recent entries. Week,
  month-to-date and distribution maths live in
  `dashboard/domain/dashboard_metrics.dart`; yearly numbers reuse
  `YearReport`. Under the stat tiles, a timesheet card shows whether the
  month's timesheet is generated and still matches the hours
  (`TimesheetStatus.compute`, `timesheets/domain/timesheet_status.dart`:
  entries/leave changed after the export's `createdAt`, or fewer entries
  than its `entryCount`; removed leave isn't detected). It shows last
  month while that has hours but no timesheet
  (`dashboardTimesheetStatusProvider`). Below it, a budgets card lists this
  year's active budgets (left / over in red / spent without a limit) and
  how many expenses are ready to send.
- `/projects` (`WorkOverviewPage`): assignment cards with total/monthly
  hours and budget progress (`AssignmentStats`). Projects themselves are
  managed on `/projects/manage`; `/assignments` redirects to `/projects`.
  The assignment create/edit dialog is `showAssignmentDialog`.
- `/clients`: searchable client list (active / archived / all) with
  assignment count and total hours (`ClientStats`), and a details view.
  Clients with projects can only be archived, not deleted, so projects
  never point at a missing client.
- `/templates`: template cards with "Apply today" and weekday defaults
  (draft until "Save changes"; shows the user's working days).
- `test/app/pages_smoke_test.dart` renders the main pages at desktop and
  phone width in debug mode, so layout errors (overflow, unbounded flex)
  fail the build. Add new pages there.

### Reports

- `YearReport.compute` (`features/reports/domain/year_report.dart`) builds
  everything on `/reports` from plain lists: monthly logged / leave /
  expected hours, totals vs the same period last year, billable share,
  overtime up to today, and breakdowns by client and assignment (top rows +
  "Other"). Booked leave counts its hours, minus matching absence entries
  that date (PTO for vacation, training for R&D; e.g. from an import), so a
  half day off next to worked hours counts in full and nothing counts twice.
  Billable time and breakdowns use only worked + overtime entries.
- Month differences compare with expected hours *so far*, so they sum to the
  overtime figure. Keep that invariant (there is a test for it).
- `entriesCsv` writes the CSV export (escaped, with formula-injection
  guard); `reportFileSaverProvider` wraps `FilePicker.saveFile`.
- Chart colors live in `core/theme/chart_colors.dart` and were checked with
  the dataviz palette validator against white. Use `ChartColors`; for
  per-entity colors use `ChartColors.forEntity` (color follows the entity,
  never its rank).

### Data layer conventions

- All data is scoped per user: `users/{uid}/<collection>`. Collections:
  `clients`, `projects`, `assignments`, `timeEntries`, `timeEntryTemplates`,
  `preferences/weekdayDefaults`, `preferences/settings`,
  `publicHolidays/{yyyy-MM-dd}`, `leaveAllowances/{year}` and
  `leaveDays/{yyyy-MM-dd}` (date as doc id, so one booking per day; queried
  by an int `year` field) and `timesheetFiles` (imported/exported xlsx
  records, queried by `month` `yyyy-MM`), `budgets` and `expenses`
  (queried by an int `year`). Imported entries and leave days
  carry an `importId`; booking or creating by hand leaves it unset.
- Repositories throw `StateError` when no user is signed in and
  `ArgumentError` on invalid input (e.g. empty names).
- Strings are trimmed; empty optional strings are stored as `null`.
- Timestamps are stored as Firestore `Timestamp`; every doc has `createdAt`
  and `updatedAt`.
- Lists are exposed as `Stream`s (`watchAll`, `watchProjects`, …) and surfaced
  through `StreamProvider.autoDispose`.
- `firebaseFirestoreProvider` lives in
  `features/clients/application/client_providers.dart`; `firebaseAuthProvider`
  lives in `features/auth/data/firebase_auth_service.dart`. Reuse them rather
  than calling `FirebaseFirestore.instance` / `FirebaseAuth.instance` directly.

### Auth & routing

- Access is limited to the single account in `allowedEmail`
  (`features/auth/data/firebase_auth_service.dart`) with a verified email.
  The same check is duplicated in the `GoRouter` redirect in `app/router.dart`
  — update both if it changes.
- Web uses `signInWithPopup`; Android uses `signInWithProvider`.
- New pages: add a `GoRoute` inside the `ShellRoute` in `router.dart` and a
  `_NavItem` in `app_shell.dart` (update the `selected` index logic too).
  Every sidebar item now has a page. The sidebar's vacation balance card
  reads `currentVacationBalanceProvider`; the daily reminder banner
  (`ReminderBanner`) sits under the top bar.
- App shell (`app/app_shell.dart`): name/photo/email come from the Firebase
  user. Top bar: menu (drawer on phones, collapses the sidebar on desktop),
  month picker (opens `/timesheets?month=yyyy-MM`), notifications bell,
  account menu, "Add time". Notifications are derived from the user's data
  by `buildNotifications` (`features/notifications/`): forgotten timer,
  nothing logged today, missing workdays, last month's timesheet not
  generated yet, expenses with a receipt not emailed yet (this and last
  year; points to Settings without an address), assignments near/over
  budget, no leave allowance. Shell
  behaviour is tested in `test/app/app_shell_test.dart`.
- Push notifications: devices register in `users/{uid}/devices/{fid}`
  (Firebase Installation ID) through `PushRegistration`
  (`notifications/data/firebase_push_registration.dart`); Settings →
  Reminders has the "Turn on" button (browsers only prompt after a click),
  and `PushListener` in the shell re-registers silently and opens the route
  of a tapped notification. Widget tests override `pushRegistrationProvider`
  with `test/helpers/fake_push_registration.dart`. Web needs the
  `FCM_VAPID_KEY` dart-define (repository variable in `deploy-web.yml`) and
  `web_static/firebase-messaging-sw.js`, which the deploy copies into the
  generated `web/` (copy it yourself for local runs).
  Android needs `firebase_messaging_installation_id_enabled` set to true in
  `AndroidManifest.xml` for this registration ("API disabled" otherwise).
- Android reminder notifications are built by the app
  (`notifications/data/android_notifications.dart`,
  `flutter_local_notifications`): `sendReminders` sends Android devices
  data-only messages (`title`, `body`, `route`, `kind`, `defaultHours`; see
  `functions/src/reminder/push.ts`), and `AndroidNotifications` shows them
  with the logo (small icon `drawable-*/ic_stat_tempo`, a white silhouette;
  large icon `drawable-nodpi/ic_notification_large`; both kept from resource
  shrinking by `res/raw/keep.xml`) and actions: "Open Tempo", and on the
  log-hours reminder "Default hours", which logs the weekday's default
  template without opening the app (`DefaultHoursService`,
  `templates/domain/default_hours.dart`: needs a default template with an
  active assignment and nothing logged today) and updates the notification.
  The background handlers (`firebaseMessagingBackgroundHandler`,
  `notificationActionBackgroundHandler`) run in their own isolate and
  initialize Firebase themselves. Needs core library desugaring in
  `android/app/build.gradle.kts`. Web keeps FCM notification messages.
  `android-build.yml` builds the APK on PRs touching `android/` or
  dependencies.

## Firebase backend (rules, functions, storage)

- `firebase/`: security rules (`firestore.rules`, `storage.rules`) and
  their emulator tests (`cd firebase && npm test`, needs Java 21). The rule
  files contain UID and email placeholders; `firebase/scripts/render-rules.mjs`
  fills them in from `ALLOWED_UID` and `ALLOWED_EMAIL` into
  `build/firebase/` (gitignored), which `firebase.json` deploys. Never
  commit the real UID or email in new files.
- `firebase.json` deploys the Storage rules to the target `app`, mapped to
  the bucket in `.firebaserc` (`tempo-76169.firebasestorage.app`;
  `demo-tempo.appspot.com` for the emulator tests). Naming the bucket keeps
  the CLI from looking up the default bucket, which fails for the CI
  service account (404) even with Firebase Storage read roles.
- Firestore: only the allowed account (pinned by UID *and* verified email)
  can read/write `users/{uid}/**`; everything else is denied.
- Storage (app bucket): `users/{uid}/timesheets/{yyyy-MM}/imported/*` is
  create-only for the owner (xlsx, < 10 MB, no overwrite/delete);
  `…/exported/*` is read-only for the owner and written by functions.
  `users/{uid}/receipts/{expenseId}/*`: owner read/create/delete (PDF or
  image, < 10 MB, no overwrite; a replaced receipt is a new timestamped
  object and the old one is deleted).
  Downloads on web need the bucket's CORS config
  (`firebase/storage-cors.json`, applied once with
  `gcloud storage buckets update gs://tempo-76169.firebasestorage.app --cors-file=firebase/storage-cors.json`).
- `functions/`: TypeScript Cloud Functions (2nd gen, `europe-west4`),
  running as the dedicated service account
  `tempo-functions@tempo-76169.iam.gserviceaccount.com` (template bucket
  read, `roles/datastore.user`, object creator on the app bucket), not the
  default compute account. `requireOwner` mirrors the rules for callable
  functions. Params: `ALLOWED_UID` and `ALLOWED_EMAIL` in gitignored
  `functions/.env.<project>`; the non-secret ones (`FUNCTIONS_SERVICE_ACCOUNT`,
  `TEMPLATE_BUCKET`, `TEMPLATE_PATH`, `TIME_ZONE`, `APP_URL`) in the
  committed `functions/.env`, matching the defaults in `config.ts`. Every
  param needs a value there, because CI deploys non-interactively.
  `cd functions && npm test`.
- `generateTimesheet` (callable, `{month: 'yyyy-MM', assignmentId}`):
  `timesheet/days.ts` builds per-day hours (finished entries on the
  assignment, absence types from any assignment, by local start date; booked
  leave with its hours minus hours already logged as that type, R&D leave
  in `Opleiding`; public holidays on empty days at hours per day). `Toelichting` gets entry descriptions, leave notes (not
  the "Imported from" note of imported leave) and holiday names. `timesheet/openvalue.ts` fills the template by label
  (like the Dart importer) and `timesheet/xlsx.ts` patches the sheet XML
  (fflate + xmldom) so images, drawings and comments are copied untouched;
  it sets `fullCalcOnLoad` and drops `calcChain.xml`. The result goes to
  `…/exported/` with a `timesheetFiles` record (`kind: exported`; earlier
  exports of the month become `superseded`). Tests use the anonymised app
  fixture as the template. In the app: `TimesheetGenerator`
  (`CloudTimesheetGenerator`, `timesheetGeneratorProvider`) and the
  "Generate" button on `/timesheets` (`generate_timesheet_dialog.dart`).
- App Check: `generateTimesheet` has `enforceAppCheck: true`. Only web
  activates App Check (`main.dart`: reCAPTCHA Enterprise with the
  `RECAPTCHA_SITE_KEY` dart-define, a repository variable in
  `deploy-web.yml`; the debug provider in debug builds, whose token must be
  registered in the console). Android's Play Integrity only accepts apps
  installed from Google Play and the APK comes from GitHub Releases, so
  Android hides "Generate" (`timesheetGenerationAvailableProvider`).
  Firestore and Storage don't enforce App Check.
- `sendReminders` (scheduled, every 15 minutes): once past the reminder
  time (settings `reminderMinute`, only when `reminderEnabled`), on a
  working day that isn't a public holiday, pushes to all devices when
  nothing is logged and the day isn't booked off in full (a half day still
  reminds), and on the month's last
  workday when no timesheet was generated. Decisions live in
  `reminder/daily.ts` (`decideDailyReminder` returns the push or why
  there is none); `preferences/reminderState.lastSentDate` keeps it to
  once a day; devices FCM reports as gone are removed. It also sends a
  weekly "N expenses ready to send" (`reminder/expenses.ts`,
  `decideExpenseReminder`: expenses of this and last year with a receipt
  and no `emailedAt`; on a working day that isn't a holiday;
  `lastExpenseReminderWeek` keeps it to once per ISO week; points to
  Settings without an address). Every run logs one line per reminder,
  "… reminder sent" or "… reminder skipped: <reason>" with the local date
  and time (`firebase functions:log --only sendReminders`). Needs
  `roles/firebasecloudmessaging.admin` on the functions' service account
  (in `scripts/setup-private-bucket.sh`). Param `APP_URL` is the link target.
- The OpenValue template (with the logo and signature embedded as images)
  lives **only** in the private bucket `gs://tempo-76169-private`
  (functions-only read; created by `scripts/setup-private-bucket.sh`).
  Never put it in the repo, the app or CI. Test fixtures derived from real files must have names and images
  (logo, signature) replaced.
- CI runs the functions and rules tests. `deploy-firebase.yml` deploys the
  rules on `main` once the `FIREBASE_SERVICE_ACCOUNT`, `ALLOWED_UID` and
  `ALLOWED_EMAIL` secrets exist (skips otherwise). `deploy-functions.yml`
  deploys the functions on `main` when `functions/` changes (same secrets;
  typecheck and tests first; writes `functions/.env.tempo-76169` from the
  secrets; `--non-interactive --force`). Its service account gets the
  deploy roles from `scripts/setup-ci-deploy.sh` (Service Account User
  on `tempo-functions`, on the Compute Engine default account that builds
  the functions, and on the App Engine default account, which the Firebase
  CLI checks; a custom role with `firebase.projects.get`; the Cloud Billing
  API enabled), which also sets the Artifact
  Registry cleanup policy so CI doesn't need to.

## Code style

- `flutter_lints` plus `prefer_single_quotes`, `always_declare_return_types`,
  `avoid_print` (see `analysis_options.yaml`).
- Use Dart 3 features already in use: `switch` expressions, `abstract
  interface class` for repository interfaces, `const` constructors.
- Colors: write the **light** hex value through `themed(...)`
  (`core/theme/tempo_palette.dart`), e.g. `themed(const Color(0xFF292D3D))`
  or a file-level getter `Color get _ink => themed(...)`; never a bare
  `Color(0x…)` or `Colors.white` for surfaces/text in UI code, or it stays
  light in the dark theme. `TempoPalette.dark` maps each light color to its
  dark counterpart: add one when introducing a new color. Widgets using
  themed colors can't be `const`. White stays `Colors.white` only as
  foreground on purple (spinners on filled buttons, the logo) and on the
  always-dark chart tooltips. `AppTheme.light` / `.dark` cover Material's
  own widgets (menus, dialogs, dropdowns, pickers, inputs).
- Logo: `core/widgets/tempo_logo.dart` draws the brand mark (`TempoMark`:
  ring, speed lines, check; vector, traced from the artwork) and
  `TempoLogo` (mark + "Tempo" wordmark); both follow the theme. Used in the
  sidebar, the sign-in page and the About dialog. App icons are PNGs
  rendered from the mark: Android `mipmap-*/ic_launcher.png`, web
  `web_static/favicon.png` and `web_static/icons/` (copied over the
  generated `web/` by `deploy-web.yml`, like the push service worker).
- Theme: `UserSettings.theme` (`ThemePreference`: light by default, dark,
  or same as device), Settings → Preferences. `TempoApp` sets
  `TempoPalette.isDark` and keys `MaterialApp` by it, so switching
  rebuilds everything. The smoke tests also render every page dark.

## Testing

Tests live in `test/` mirroring `lib/features/...`, mostly domain logic plus
a few widget tests that override Riverpod providers with fakes. Firestore repositories are not unit-tested; if adding
tests for them, inject fakes via the constructor (`firestore:`, `auth:`).

## Release & secrets

- Android release APKs are built on GitHub Release publish
  (`android-release.yml`) using keystore secrets; never commit
  `android/key.properties` or `*.jks`.
- Web deploy (`deploy-web.yml`) runs on push to `main`; it generates the
  `web/` platform at build time (`flutter create . --platforms web`), so no
  `web/` folder is committed.
- `google-services.json` and `firebase_options.dart` are committed Firebase
  client config (not secrets).
