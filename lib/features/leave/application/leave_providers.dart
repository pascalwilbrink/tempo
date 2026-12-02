import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../data/firestore_leave_repository.dart';
import '../domain/leave_allowance.dart';
import '../domain/leave_balance.dart';
import '../domain/leave_day.dart';
import '../domain/leave_repository.dart';

final leaveRepositoryProvider = Provider<LeaveRepository>((ref) {
  return FirestoreLeaveRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final leaveAllowanceProvider = StreamProvider.autoDispose
    .family<LeaveAllowance?, int>((ref, year) {
      return ref
          .watch(leaveRepositoryProvider)
          .watchAllowance(
            year,
            hoursPerDay: ref.watch(
              settingsProvider.select((s) => s.hoursPerDay),
            ),
          );
    });

final leaveDaysProvider = StreamProvider.autoDispose
    .family<List<LeaveDay>, int>((ref, year) {
      return ref
          .watch(leaveRepositoryProvider)
          .watchLeaveDays(
            year,
            hoursPerDay: ref.watch(
              settingsProvider.select((s) => s.hoursPerDay),
            ),
          );
    });

/// Vacation balance for the current year, or `null` while loading or when no
/// allowance has been configured. Used by the sidebar balance card.
final currentVacationBalanceProvider = Provider.autoDispose<LeaveBalance?>((
  ref,
) {
  final now = DateTime.now();
  final allowance = ref.watch(leaveAllowanceProvider(now.year)).valueOrNull;
  final days = ref.watch(leaveDaysProvider(now.year)).valueOrNull;
  if (allowance == null || days == null) return null;
  return LeaveBalance.compute(
    type: LeaveType.vacation,
    allowance: allowance.hoursFor(LeaveType.vacation),
    days: days,
    today: now,
  );
});
