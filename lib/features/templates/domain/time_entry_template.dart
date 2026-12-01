import '../../time_tracking/domain/time_entry.dart';

class TimeEntryTemplate {
  const TimeEntryTemplate({
    required this.id,
    required this.name,
    required this.startMinute,
    required this.endMinute,
    this.notes,
    this.type = TimeEntryType.worked,
  });

  final String id;
  final String name;
  final int startMinute;
  final int endMinute;
  final String? notes;
  final TimeEntryType type;

  String get timeRange =>
      '${_formatTime(startMinute)} – ${_formatTime(endMinute)}';

  static String _formatTime(int minute) {
    final hours = (minute ~/ 60).toString().padLeft(2, '0');
    final minutes = (minute % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }
}
