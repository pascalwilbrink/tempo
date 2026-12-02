/// A day off for everyone (e.g. King's Day), excluded from expected hours.
class PublicHoliday {
  const PublicHoliday({required this.date, required this.name});

  /// Local calendar date (midnight).
  final DateTime date;
  final String name;

  /// Stable document id for the date, e.g. `2026-04-27`.
  String get id {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  @override
  bool operator ==(Object other) =>
      other is PublicHoliday && other.date == date && other.name == name;

  @override
  int get hashCode => Object.hash(date, name);

  @override
  String toString() => 'PublicHoliday($id, $name)';
}

/// A holiday suggested by a [HolidayCalendar], with whether it should be
/// selected by default.
class SuggestedHoliday {
  const SuggestedHoliday(
    this.holiday, {
    this.selectedByDefault = true,
    this.note,
  });

  final PublicHoliday holiday;
  final bool selectedByDefault;

  /// Why it may not apply (e.g. only a day off in some contracts).
  final String? note;
}

/// Source of public holidays for a country or region.
abstract interface class HolidayCalendar {
  String get name;

  List<SuggestedHoliday> holidaysFor(int year);
}
