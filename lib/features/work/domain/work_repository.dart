import 'assignment.dart';
import 'project.dart';

abstract interface class WorkRepository {
  Stream<List<Project>> watchProjects();
  Future<Project> createProject({
    required String clientId,
    required String name,
    String? description,
  });
  Future<void> updateProject(Project project);
  Future<void> setProjectArchived(String id, bool archived);

  Stream<List<Assignment>> watchAssignments();
  Future<Assignment> createAssignment({
    required String projectId,
    required String name,
    String? description,
    required bool isBillable,
    double? hourlyRate,
    double? budgetHours,
  });
  Future<void> updateAssignment(Assignment assignment);
  Future<void> setAssignmentArchived(String id, bool archived);
}
