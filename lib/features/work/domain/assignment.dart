class Assignment {
  const Assignment({
    required this.id,
    required this.projectId,
    required this.name,
    this.description,
    required this.isBillable,
    this.hourlyRate,
    this.budgetHours,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String projectId;
  final String name;
  final String? description;
  final bool isBillable;
  final double? hourlyRate;

  /// Optional hour budget for the whole assignment.
  final double? budgetHours;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
}
