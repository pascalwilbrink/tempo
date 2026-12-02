class Client {
  const Client({
    required this.id,
    required this.name,
    this.notes,
    this.email,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;

  /// Short description shown under the name (e.g. what the client does).
  final String? notes;
  final String? email;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
}
