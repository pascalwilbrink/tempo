import 'package:intl/intl.dart';

/// How full dates are shown across Tempo.
enum DateDisplayFormat {
  medium,
  dayMonthYear,
  iso;

  String get storageValue => name;

  static DateDisplayFormat fromStorageValue(Object? value) =>
      DateDisplayFormat.values.firstWhere(
        (format) => format.name == value,
        orElse: () => DateDisplayFormat.medium,
      );

  String format(DateTime date) => switch (this) {
    medium => DateFormat.yMMMd().format(date),
    dayMonthYear => DateFormat('dd/MM/yyyy').format(date),
    iso => DateFormat('yyyy-MM-dd').format(date),
  };
}

/// Light or dark colors. Light by default; [system] follows the device.
enum ThemePreference {
  light,
  dark,
  system;

  String get label => switch (this) {
    light => 'Light',
    dark => 'Dark',
    system => 'Same as device',
  };

  String get storageValue => name;

  static ThemePreference fromStorageValue(Object? value) =>
      ThemePreference.values.firstWhere(
        (theme) => theme.name == value,
        orElse: () => ThemePreference.light,
      );
}

/// Personal preferences, stored in `users/{uid}/preferences/settings`.
class UserSettings {
  const UserSettings({
    this.workingDays = const {
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
    },
    this.hoursPerDay = 8,
    this.weeklyHours = 40,
    this.reminderEnabled = false,
    this.reminderMinute = 17 * 60,
    this.reminderWorkingDaysOnly = true,
    this.dateFormat = DateDisplayFormat.medium,
    this.use24HourClock = true,
    this.theme = ThemePreference.light,
    this.expenseEmail,
    this.expenseEmailSubject,
    this.expenseEmailBody,
  });

  factory UserSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const UserSettings();
    const defaults = UserSettings();
    final days = (map['workingDays'] as List?)
        ?.whereType<num>()
        .map((day) => day.toInt())
        .where((day) => day >= DateTime.monday && day <= DateTime.sunday)
        .toSet();
    return UserSettings(
      workingDays: days ?? defaults.workingDays,
      hoursPerDay: (map['hoursPerDay'] as num?)?.toDouble() ?? 8,
      weeklyHours: (map['weeklyHours'] as num?)?.toDouble() ?? 40,
      reminderEnabled: map['reminderEnabled'] as bool? ?? false,
      reminderMinute: (map['reminderMinute'] as num?)?.toInt() ?? 17 * 60,
      reminderWorkingDaysOnly: map['reminderWorkingDaysOnly'] as bool? ?? true,
      dateFormat: DateDisplayFormat.fromStorageValue(map['dateFormat']),
      use24HourClock: map['use24HourClock'] as bool? ?? true,
      theme: ThemePreference.fromStorageValue(map['theme']),
      expenseEmail: _email(map['expenseEmail']),
      expenseEmailSubject: _text(map['expenseEmailSubject']),
      expenseEmailBody: _text(map['expenseEmailBody']),
    );
  }

  /// ISO weekdays (`DateTime.monday` … `DateTime.sunday`) normally worked.
  final Set<int> workingDays;
  final double hoursPerDay;

  /// Expected hours per week, used for overtime.
  final double weeklyHours;
  final bool reminderEnabled;

  /// Minutes after midnight at which the daily reminder appears.
  final int reminderMinute;
  final bool reminderWorkingDaysOnly;
  final DateDisplayFormat dateFormat;
  final bool use24HourClock;

  /// Light (default), dark, or the device's setting.
  final ThemePreference theme;

  /// Where expenses (with their receipt) are emailed, from Settings →
  /// Budgets. `null` until set.
  final String? expenseEmail;

  /// The expense email's subject and body with `{{placeholder}}`s (see
  /// `ExpenseEmailTemplate`); `null` uses the default text.
  final String? expenseEmailSubject;
  final String? expenseEmailBody;

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static String? _email(Object? value) {
    final text = value is String ? value.trim() : '';
    return isValidEmail(text) ? text : null;
  }

  Map<String, dynamic> toMap() => {
    'workingDays': workingDays.toList()..sort(),
    'hoursPerDay': hoursPerDay,
    'weeklyHours': weeklyHours,
    'reminderEnabled': reminderEnabled,
    'reminderMinute': reminderMinute,
    'reminderWorkingDaysOnly': reminderWorkingDaysOnly,
    'dateFormat': dateFormat.storageValue,
    'use24HourClock': use24HourClock,
    'theme': theme.storageValue,
    'expenseEmail': expenseEmail,
    'expenseEmailSubject': expenseEmailSubject,
    'expenseEmailBody': expenseEmailBody,
  };

  UserSettings copyWith({
    Set<int>? workingDays,
    double? hoursPerDay,
    double? weeklyHours,
    bool? reminderEnabled,
    int? reminderMinute,
    bool? reminderWorkingDaysOnly,
    DateDisplayFormat? dateFormat,
    bool? use24HourClock,
    ThemePreference? theme,
    Object? expenseEmail = _keep,
    Object? expenseEmailSubject = _keep,
    Object? expenseEmailBody = _keep,
  }) => UserSettings(
    workingDays: workingDays ?? this.workingDays,
    hoursPerDay: hoursPerDay ?? this.hoursPerDay,
    weeklyHours: weeklyHours ?? this.weeklyHours,
    reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    reminderMinute: reminderMinute ?? this.reminderMinute,
    reminderWorkingDaysOnly:
        reminderWorkingDaysOnly ?? this.reminderWorkingDaysOnly,
    dateFormat: dateFormat ?? this.dateFormat,
    use24HourClock: use24HourClock ?? this.use24HourClock,
    theme: theme ?? this.theme,
    expenseEmail: identical(expenseEmail, _keep)
        ? this.expenseEmail
        : expenseEmail as String?,
    expenseEmailSubject: identical(expenseEmailSubject, _keep)
        ? this.expenseEmailSubject
        : expenseEmailSubject as String?,
    expenseEmailBody: identical(expenseEmailBody, _keep)
        ? this.expenseEmailBody
        : expenseEmailBody as String?,
  );

  static const _keep = Object();

  bool isWorkingDay(DateTime date) => workingDays.contains(date.weekday);

  /// Working days in the month of [month], leaving out [holidays]
  /// (dates at midnight).
  List<DateTime> workingDaysInMonth(
    DateTime month, {
    Set<DateTime> holidays = const {},
  }) => [
    for (
      var day = DateTime(month.year, month.month);
      day.month == month.month;
      day = DateTime(day.year, day.month, day.day + 1)
    )
      if (isWorkingDay(day) && !holidays.contains(day)) day,
  ];

  double expectedHoursInMonth(
    DateTime month, {
    Set<DateTime> holidays = const {},
  }) => workingDaysInMonth(month, holidays: holidays).length * hoursPerDay;

  /// Whether the daily reminder should show at [now], given whether any
  /// time has been logged today and whether today is a public holiday.
  bool shouldRemind({
    required DateTime now,
    required bool loggedToday,
    bool isHoliday = false,
  }) {
    if (!reminderEnabled || loggedToday) return false;
    if (reminderWorkingDaysOnly && (!isWorkingDay(now) || isHoliday)) {
      return false;
    }
    return now.hour * 60 + now.minute >= reminderMinute;
  }

  @override
  bool operator ==(Object other) =>
      other is UserSettings &&
      other.workingDays.length == workingDays.length &&
      other.workingDays.containsAll(workingDays) &&
      other.hoursPerDay == hoursPerDay &&
      other.weeklyHours == weeklyHours &&
      other.reminderEnabled == reminderEnabled &&
      other.reminderMinute == reminderMinute &&
      other.reminderWorkingDaysOnly == reminderWorkingDaysOnly &&
      other.dateFormat == dateFormat &&
      other.use24HourClock == use24HourClock &&
      other.theme == theme &&
      other.expenseEmail == expenseEmail &&
      other.expenseEmailSubject == expenseEmailSubject &&
      other.expenseEmailBody == expenseEmailBody;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(workingDays),
    hoursPerDay,
    weeklyHours,
    reminderEnabled,
    reminderMinute,
    reminderWorkingDaysOnly,
    dateFormat,
    use24HourClock,
    theme,
    expenseEmail,
    expenseEmailSubject,
    expenseEmailBody,
  );
}

/// A plain `name@domain.tld` check, enough to catch typos.
bool isValidEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
