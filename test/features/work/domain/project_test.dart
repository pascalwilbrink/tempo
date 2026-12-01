import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/work/domain/project.dart';

void main() {
  test('stores project ownership and archive state', () {
    final now = DateTime.utc(2026, 12, 1);
    final project = Project(
      id: 'project-1',
      clientId: 'client-1',
      name: 'Website',
      description: 'Website redesign',
      isArchived: false,
      createdAt: now,
      updatedAt: now,
    );

    expect(project.id, 'project-1');
    expect(project.clientId, 'client-1');
    expect(project.name, 'Website');
    expect(project.isArchived, isFalse);
  });
}
