enum TimeEntryType {
  worked,
  overtime,
  sickLeave,
  pto,
  publicHoliday,
  available,
  training,
  other,
  standby;

  String get label => switch (this) {
    worked => 'Worked',
    overtime => 'Overtime',
    sickLeave => 'Sick leave',
    pto => 'PTO',
    publicHoliday => 'Public holiday',
    available => 'Available',
    training => 'Training',
    other => 'Other',
    standby => 'Standby',
  };

  String get storageValue => switch (this) {
    sickLeave => 'sick_leave',
    publicHoliday => 'public_holiday',
    _ => name,
  };

  static TimeEntryType fromStorageValue(String? value) => switch (value) {
    'overtime' => TimeEntryType.overtime,
    'sick_leave' => TimeEntryType.sickLeave,
    'pto' => TimeEntryType.pto,
    'public_holiday' => TimeEntryType.publicHoliday,
    'available' => TimeEntryType.available,
    'training' => TimeEntryType.training,
    'other' => TimeEntryType.other,
    'standby' => TimeEntryType.standby,
    _ => TimeEntryType.worked,
  };
}

class TimeEntry {
  const TimeEntry({
    required this.id,
    required this.assignmentId,
    required this.startedAt,
    this.endedAt,
    this.description,
    this.type = TimeEntryType.worked,
    required this.createdAt,
    required this.updatedAt,
    this.importId,
  });

  final String id;
  final String assignmentId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final String? description;
  final TimeEntryType type;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The imported timesheet file that created this entry, if any
  /// (`timesheetFiles/{importId}`). Re-importing that month replaces it.
  final String? importId;

  /// Whether the entry was changed after it was created (e.g. edited after
  /// an import).
  bool get wasEdited =>
      updatedAt.difference(createdAt) > const Duration(seconds: 1);

  bool get isRunning => endedAt == null;

  Duration get duration {
    final end = endedAt ?? DateTime.now();
    final value = end.difference(startedAt);
    return value.isNegative ? Duration.zero : value;
  }
}
