import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/assignment.dart';
import '../domain/project.dart';
import '../domain/work_repository.dart';

class FirestoreWorkRepository implements WorkRepository {
  FirestoreWorkRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _projects =>
      _userCollection('projects');

  CollectionReference<Map<String, dynamic>> get _assignments =>
      _userCollection('assignments');

  CollectionReference<Map<String, dynamic>> _userCollection(String name) {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access work data.');
    }
    return _firestore.collection('users').doc(user.uid).collection(name);
  }

  @override
  Stream<List<Project>> watchProjects() => _projects
      .orderBy('name')
      .snapshots()
      .map((snapshot) => snapshot.docs.map(_projectFromDocument).toList());

  @override
  Future<Project> createProject({
    required String clientId,
    required String name,
    String? description,
  }) async {
    final normalizedName = _requiredName(name);
    final now = DateTime.now();
    final reference = _projects.doc();
    final normalizedDescription = _normalize(description);
    await reference.set({
      'clientId': clientId,
      'name': normalizedName,
      'description': normalizedDescription,
      'isArchived': false,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });
    return Project(
      id: reference.id,
      clientId: clientId,
      name: normalizedName,
      description: normalizedDescription,
      isArchived: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateProject(Project project) async {
    await _projects.doc(project.id).update({
      'clientId': project.clientId,
      'name': _requiredName(project.name),
      'description': _normalize(project.description),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> setProjectArchived(String id, bool archived) =>
      _projects.doc(id).update({
        'isArchived': archived,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      });

  @override
  Stream<List<Assignment>> watchAssignments() => _assignments
      .orderBy('name')
      .snapshots()
      .map((snapshot) => snapshot.docs.map(_assignmentFromDocument).toList());

  @override
  Future<Assignment> createAssignment({
    required String projectId,
    required String name,
    String? description,
    required bool isBillable,
    double? hourlyRate,
    double? budgetHours,
  }) async {
    _checkBudget(budgetHours);
    if (hourlyRate != null && hourlyRate < 0) {
      throw ArgumentError.value(
        hourlyRate,
        'hourlyRate',
        'Rate cannot be negative.',
      );
    }
    final normalizedName = _requiredName(name);
    final now = DateTime.now();
    final reference = _assignments.doc();
    final normalizedDescription = _normalize(description);
    await reference.set({
      'projectId': projectId,
      'name': normalizedName,
      'description': normalizedDescription,
      'isBillable': isBillable,
      'hourlyRate': hourlyRate,
      'budgetHours': budgetHours,
      'isArchived': false,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });
    return Assignment(
      id: reference.id,
      projectId: projectId,
      name: normalizedName,
      description: normalizedDescription,
      isBillable: isBillable,
      hourlyRate: hourlyRate,
      budgetHours: budgetHours,
      isArchived: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateAssignment(Assignment assignment) async {
    if (assignment.hourlyRate != null && assignment.hourlyRate! < 0) {
      throw ArgumentError.value(
        assignment.hourlyRate,
        'hourlyRate',
        'Rate cannot be negative.',
      );
    }
    _checkBudget(assignment.budgetHours);
    await _assignments.doc(assignment.id).update({
      'projectId': assignment.projectId,
      'name': _requiredName(assignment.name),
      'description': _normalize(assignment.description),
      'isBillable': assignment.isBillable,
      'hourlyRate': assignment.hourlyRate,
      'budgetHours': assignment.budgetHours,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> setAssignmentArchived(String id, bool archived) =>
      _assignments.doc(id).update({
        'isArchived': archived,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      });

  Project _projectFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return Project(
      id: doc.id,
      clientId: data['clientId'] as String,
      name: data['name'] as String,
      description: data['description'] as String?,
      isArchived: data['isArchived'] as bool? ?? false,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }

  Assignment _assignmentFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return Assignment(
      id: doc.id,
      projectId: data['projectId'] as String,
      name: data['name'] as String,
      description: data['description'] as String?,
      isBillable: data['isBillable'] as bool? ?? true,
      hourlyRate: (data['hourlyRate'] as num?)?.toDouble(),
      budgetHours: (data['budgetHours'] as num?)?.toDouble(),
      isArchived: data['isArchived'] as bool? ?? false,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }

  void _checkBudget(double? budgetHours) {
    if (budgetHours != null && budgetHours <= 0) {
      throw ArgumentError.value(
        budgetHours,
        'budgetHours',
        'Budget must be more than zero hours.',
      );
    }
  }

  String _requiredName(String name) {
    final normalized = name.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Name cannot be empty.');
    }
    return normalized;
  }

  String? _normalize(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
