import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../application/time_tracking_providers.dart';
import '../domain/time_entry.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _purple => themed(const Color(0xFF5A4BE5));

/// The running timer, if any.
final runningEntryProvider = Provider.autoDispose<TimeEntry?>((ref) {
  final entries = ref.watch(timeEntriesProvider).valueOrNull ?? const [];
  return entries.where((entry) => entry.isRunning).firstOrNull;
});

/// Asks for an assignment and description, then starts a timer.
Future<void> startTimer(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final active =
      (ref.read(assignmentsProvider).valueOrNull ?? const <Assignment>[])
          .where((a) => !a.isArchived)
          .toList();
  if (active.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Create an active assignment before tracking time.'),
      ),
    );
    return;
  }
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (_) => _StartTimerDialog(assignments: active),
  );
  if (result == null) return;
  try {
    await ref
        .read(timeEntryRepositoryProvider)
        .startTimer(assignmentId: result.$1, description: result.$2);
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not start timer: $error')),
    );
  }
}

class _StartTimerDialog extends StatefulWidget {
  const _StartTimerDialog({required this.assignments});

  final List<Assignment> assignments;

  @override
  State<_StartTimerDialog> createState() => _StartTimerDialogState();
}

class _StartTimerDialogState extends State<_StartTimerDialog> {
  late String _assignmentId = widget.assignments.first.id;
  final _description = TextEditingController();

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _start() =>
      Navigator.pop(context, (_assignmentId, _description.text.trim()));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Start a timer'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _assignmentId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Assignment'),
            items: [
              for (final assignment in widget.assignments)
                DropdownMenuItem(
                  value: assignment.id,
                  child: Text(assignment.name),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _assignmentId = value);
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _description,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'What are you working on?',
              hintText: 'Optional description',
            ),
            onSubmitted: (_) => _start(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _start, child: const Text('Start timer')),
    ],
  );
}

/// A bar showing the running timer with a live clock and a Stop button.
/// Renders nothing when no timer runs.
class RunningTimerBar extends ConsumerStatefulWidget {
  const RunningTimerBar({super.key});

  @override
  ConsumerState<RunningTimerBar> createState() => _RunningTimerBarState();
}

class _RunningTimerBarState extends ConsumerState<RunningTimerBar> {
  Timer? _ticker;
  bool _stopping = false;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _syncTicker(bool running) {
    if (running && _ticker == null) {
      _ticker = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else if (!running) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  Future<void> _stop(TimeEntry entry) async {
    setState(() => _stopping = true);
    try {
      await ref.read(timeEntryRepositoryProvider).stopTimer(entry.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not stop timer: $error')));
      }
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(runningEntryProvider);
    _syncTicker(entry != null);
    if (entry == null) return const SizedBox.shrink();
    final assignment = (ref.watch(assignmentsProvider).valueOrNull ?? [])
        .where((a) => a.id == entry.assignmentId)
        .firstOrNull;
    final elapsed = DateTime.now().difference(entry.startedAt);
    String two(int value) => value.toString().padLeft(2, '0');
    final clock =
        '${two(elapsed.inHours)}:${two(elapsed.inMinutes % 60)}:'
        '${two(elapsed.inSeconds % 60)}';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      decoration: BoxDecoration(
        color: themed(const Color(0xFFF1F0FF)),
        border: Border.all(color: themed(const Color(0xFFE4E1FB))),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: _purple, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assignment?.name ?? 'Timer running',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                if (entry.description != null)
                  Text(
                    entry.description!,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            clock,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: _stopping ? null : () => _stop(entry),
            icon: const Icon(Icons.stop_rounded, size: 18),
            label: const Text('Stop'),
          ),
        ],
      ),
    );
  }
}
