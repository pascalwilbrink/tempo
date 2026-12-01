import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/work/domain/assignment.dart';

void main() {
  test('stores assignment billing details and project ownership', () {
    final now = DateTime.utc(2026, 12, 1);
    final assignment = Assignment(
      id: 'assignment-1',
      projectId: 'project-1',
      name: 'Development',
      isBillable: true,
      hourlyRate: 95,
      isArchived: false,
      createdAt: now,
      updatedAt: now,
    );

    expect(assignment.projectId, 'project-1');
    expect(assignment.isBillable, isTrue);
    expect(assignment.hourlyRate, 95);
    expect(assignment.isArchived, isFalse);
  });
}
