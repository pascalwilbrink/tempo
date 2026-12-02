import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../data/firestore_public_holiday_repository.dart';
import '../domain/dutch_holiday_calendar.dart';
import '../domain/public_holiday.dart';
import '../domain/public_holiday_repository.dart';

final publicHolidayRepositoryProvider = Provider<PublicHolidayRepository>((
  ref,
) {
  return FirestorePublicHolidayRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

/// Calendars offered when filling in holidays. Add other countries here.
final holidayCalendarsProvider = Provider<List<HolidayCalendar>>((ref) {
  return const [DutchHolidayCalendar()];
});

final publicHolidaysProvider = StreamProvider.autoDispose
    .family<List<PublicHoliday>, int>((ref, year) {
      return ref.watch(publicHolidayRepositoryProvider).watchHolidays(year);
    });

/// Holiday dates for [year]; empty while loading.
final publicHolidayDatesProvider = Provider.autoDispose
    .family<Set<DateTime>, int>((ref, year) {
      final holidays = ref.watch(publicHolidaysProvider(year)).valueOrNull;
      return {for (final holiday in holidays ?? const []) holiday.date};
    });
