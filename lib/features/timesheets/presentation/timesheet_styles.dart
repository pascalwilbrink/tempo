import 'package:flutter/material.dart';

import '../../time_tracking/domain/time_entry.dart';

const tsInk = Color(0xFF292D3D);
const tsMuted = Color(0xFF858A9A);
const tsSubtle = Color(0xFFA0A4B1);
const tsPurple = Color(0xFF5A4BE5);
const tsBorder = Color(0xFFE9EAF0);
const tsDanger = Color(0xFFCE5252);
const tsWarning = Color(0xFFD9822B);

/// Background and foreground colors for a time entry type chip.
(Color, Color) typeChipColors(TimeEntryType type) => switch (type) {
  TimeEntryType.worked => (const Color(0xFFF0F1F5), const Color(0xFF74798A)),
  TimeEntryType.overtime => (const Color(0xFFFFF1E6), const Color(0xFFB8662A)),
  TimeEntryType.sickLeave => (const Color(0xFFFDECEC), const Color(0xFFB64545)),
  TimeEntryType.pto || TimeEntryType.publicHoliday => (
    const Color(0xFFEAF5EE),
    const Color(0xFF4F9068),
  ),
  TimeEntryType.training => (const Color(0xFFEEF1FE), const Color(0xFF5468C8)),
  TimeEntryType.available ||
  TimeEntryType.standby => (const Color(0xFFF0EEFF), tsPurple),
  TimeEntryType.other => (const Color(0xFFF3F3F3), const Color(0xFF6B6B6B)),
};

class TypeChip extends StatelessWidget {
  const TypeChip({required this.type, this.hours, super.key});

  final TimeEntryType type;
  final double? hours;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = typeChipColors(type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        hours == null ? type.label : '${type.label} ${formatHours(hours!)}',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

String formatHours(double hours) => '${hours.toStringAsFixed(1)}h';

class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: tsBorder),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}
