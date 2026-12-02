import 'package:flutter/material.dart';

import '../../timesheets/presentation/timesheets_page.dart';

/// Time tracking: the month's entries (shared with Timesheets, as in the
/// design) plus timer controls.
class TimeTrackingPage extends StatelessWidget {
  const TimeTrackingPage({super.key});

  @override
  Widget build(BuildContext context) => const TimesheetsPage.timeTracking();
}
