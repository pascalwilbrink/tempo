import '../../time_tracking/domain/time_entry.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';

/// Engagement and logged hours for one client.
class ClientStats {
  const ClientStats({
    this.projectIds = const {},
    this.activeAssignments = 0,
    this.totalHours = 0,
    this.monthHours = 0,
    this.lastEntry,
  });

  final Set<String> projectIds;

  /// Non-archived assignments under the client's projects.
  final int activeAssignments;
  final double totalHours;

  /// Hours in the current calendar month.
  final double monthHours;
  final DateTime? lastEntry;

  bool get hasProjects => projectIds.isNotEmpty;

  /// Stats per client id, as of [today].
  static Map<String, ClientStats> forClients({
    required List<Project> projects,
    required List<Assignment> assignments,
    required List<TimeEntry> entries,
    required DateTime today,
  }) {
    final clientOfProject = {for (final p in projects) p.id: p.clientId};
    final clientOfAssignment = {
      for (final a in assignments)
        if (clientOfProject[a.projectId] != null)
          a.id: clientOfProject[a.projectId]!,
    };
    final projectIds = <String, Set<String>>{};
    for (final project in projects) {
      projectIds.putIfAbsent(project.clientId, () => {}).add(project.id);
    }
    final active = <String, int>{};
    for (final assignment in assignments) {
      final client = clientOfAssignment[assignment.id];
      if (client != null && !assignment.isArchived) {
        active[client] = (active[client] ?? 0) + 1;
      }
    }
    final total = <String, double>{};
    final month = <String, double>{};
    final last = <String, DateTime>{};
    for (final entry in entries) {
      final client = clientOfAssignment[entry.assignmentId];
      if (client == null) continue;
      final hours = entry.duration.inSeconds / Duration.secondsPerHour;
      total[client] = (total[client] ?? 0) + hours;
      if (entry.startedAt.year == today.year &&
          entry.startedAt.month == today.month) {
        month[client] = (month[client] ?? 0) + hours;
      }
      if (last[client] == null || entry.startedAt.isAfter(last[client]!)) {
        last[client] = entry.startedAt;
      }
    }
    return {
      for (final client in {...projectIds.keys, ...total.keys})
        client: ClientStats(
          projectIds: projectIds[client] ?? const {},
          activeAssignments: active[client] ?? 0,
          totalHours: total[client] ?? 0,
          monthHours: month[client] ?? 0,
          lastEntry: last[client],
        ),
    };
  }
}

/// Up to two initials from a client name: "Northstar Labs" → "NL".
String clientInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    final word = words.first;
    return word.substring(0, word.length < 2 ? word.length : 2).toUpperCase();
  }
  return words.take(2).map((w) => w[0].toUpperCase()).join();
}
