import 'time_entry_template.dart';

abstract interface class TemplateRepository {
  Stream<List<TimeEntryTemplate>> watchTemplates();

  Stream<Map<int, String>> watchWeekdayDefaults();

  Future<void> createTemplate({
    required String name,
    required int startMinute,
    required int endMinute,
    required String? notes,
    required String type,
    String? assignmentId,
  });

  Future<void> updateTemplate(TimeEntryTemplate template);

  Future<void> deleteTemplate(String id);

  Future<void> setWeekdayDefault(int weekday, String? templateId);
}
