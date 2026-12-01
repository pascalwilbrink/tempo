class Project {
  const Project({
    required this.id,
    required this.clientId,
    required this.name,
    this.description,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String clientId;
  final String name;
  final String? description;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
}
