class TimeEntry {
  const TimeEntry({
    required this.id,
    required this.assignmentId,
    required this.startedAt,
    this.endedAt,
    this.description,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String assignmentId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isRunning => endedAt == null;

  Duration get duration {
    final end = endedAt ?? DateTime.now();
    final value = end.difference(startedAt);
    return value.isNegative ? Duration.zero : value;
  }
}
