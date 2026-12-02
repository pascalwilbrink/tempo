import 'public_holiday.dart';

abstract interface class PublicHolidayRepository {
  Stream<List<PublicHoliday>> watchHolidays(int year);

  /// Adds [holidays]; an existing holiday on the same date is replaced.
  Future<void> saveHolidays(List<PublicHoliday> holidays);

  Future<void> removeHoliday(DateTime date);
}
