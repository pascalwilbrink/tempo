class Assignment {
  const Assignment({
    required this.id,
    required this.projectId,
    required this.name,
    this.description,
    required this.isBillable,
    this.hourlyRate,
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
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
}
