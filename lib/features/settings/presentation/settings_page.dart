import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../budgets/presentation/budget_settings.dart';
import '../../holidays/application/public_holiday_providers.dart';
import '../../holidays/presentation/manage_holidays_dialog.dart';
import '../../leave/application/leave_providers.dart';
import '../../leave/domain/leave_allowance.dart';
import '../../notifications/application/notification_providers.dart';
import '../../notifications/domain/push_registration.dart';
import '../application/settings_providers.dart';
import '../domain/user_settings.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _subtle => themed(const Color(0xFFA0A4B1));
Color get _purple => themed(const Color(0xFF5A4BE5));
Color get _lavender => themed(const Color(0xFFF0EEFF));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _danger => themed(const Color(0xFFCE5252));

enum _Section {
  profile('Profile', 'Your account and sign-in.'),
  schedule(
    'Working schedule',
    'Used for expected hours and registration status.',
  ),
  reminders('Reminders', 'A daily nudge to log your hours.'),
  leave('Leave allowances', 'Your vacation and R&D hours for this year.'),
  budgets(
    'Budgets',
    'Yearly budgets you spend from, such as R&D or working from home.',
  ),
  preferences('Preferences', 'Theme, and how dates and times appear.');

  const _Section(this.title, this.subtitle);

  final String title;
  final String subtitle;
}

const _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

String _formatNumber(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

double? _parseNumber(String text) {
  final trimmed = text.trim().replaceAll(',', '.');
  return trimmed.isEmpty ? 0 : double.tryParse(trimmed);
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _year = DateTime.now().year;
  _Section _section = _Section.schedule;

  UserSettings? _saved;
  late UserSettings _draft;
  LeaveAllowance? _savedAllowance;
  bool _allowanceLoaded = false;
  bool _allowanceTouched = false;
  bool _saving = false;
  String? _error;

  final _hoursPerDay = TextEditingController();
  final _weeklyHours = TextEditingController();
  final _vacation = TextEditingController();
  final _rnd = TextEditingController();
  final _carryOver = TextEditingController();

  var _initialized = false;

  @override
  void initState() {
    super.initState();
    // Load stored values, and pick up remote changes while nothing is edited.
    ref.listenManual(settingsStreamProvider, (_, next) {
      final stored = next.valueOrNull;
      if (stored == null || (_saved != null && _settingsDirty)) return;
      if (stored == _saved) return;
      _loadSettings(stored);
      if (_initialized) setState(() {});
    }, fireImmediately: true);
    ref.listenManual(leaveAllowanceProvider(_year), (_, next) {
      if (!next.hasValue || _allowanceTouched) return;
      if (_allowanceLoaded && next.value == _savedAllowance) return;
      _loadAllowance(next.value);
      if (_initialized) setState(() {});
    }, fireImmediately: true);
    _initialized = true;
  }

  @override
  void dispose() {
    for (final controller in [
      _hoursPerDay,
      _weeklyHours,
      _vacation,
      _rnd,
      _carryOver,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _settingsDirty => _saved != null && _draft != _saved;

  bool get _dirty => _settingsDirty || _allowanceTouched;

  void _loadSettings(UserSettings settings) {
    _saved = settings;
    _draft = settings;
    _hoursPerDay.text = _formatNumber(settings.hoursPerDay);
    _weeklyHours.text = _formatNumber(settings.weeklyHours);
  }

  void _loadAllowance(LeaveAllowance? allowance) {
    _savedAllowance = allowance;
    _allowanceLoaded = true;
    _allowanceTouched = false;
    _vacation.text = allowance == null
        ? ''
        : _formatNumber(allowance.vacationHours);
    _rnd.text = allowance == null ? '' : _formatNumber(allowance.rndHours);
    _carryOver.text = allowance == null
        ? ''
        : _formatNumber(allowance.carryOverHours);
  }

  /// Updates the draft; keeps weekly hours in step with the schedule while
  /// the user hasn't set a custom value.
  void _updateSchedule({Set<int>? workingDays, double? hoursPerDay}) {
    final linked =
        _draft.weeklyHours == _draft.workingDays.length * _draft.hoursPerDay;
    var next = _draft.copyWith(
      workingDays: workingDays,
      hoursPerDay: hoursPerDay,
    );
    if (linked) {
      next = next.copyWith(
        weeklyHours: next.workingDays.length * next.hoursPerDay,
      );
      _weeklyHours.text = _formatNumber(next.weeklyHours);
    }
    setState(() => _draft = next);
  }

  void _discard() {
    setState(() {
      _error = null;
      _loadSettings(_saved!);
      _loadAllowance(_savedAllowance);
    });
  }

  String? _validate() {
    final hours = double.tryParse(
      _hoursPerDay.text.trim().replaceAll(',', '.'),
    );
    if (hours == null || hours <= 0 || hours > 24) {
      return 'Hours per day must be between 0 and 24.';
    }
    final weekly = double.tryParse(
      _weeklyHours.text.trim().replaceAll(',', '.'),
    );
    if (weekly == null || weekly < 0 || weekly > 168) {
      return 'Expected hours per week must be between 0 and 168.';
    }
    if (_draft.workingDays.isEmpty) return 'Select at least one working day.';
    if (_allowanceTouched) {
      for (final controller in [_vacation, _rnd, _carryOver]) {
        final value = _parseNumber(controller.text);
        if (value == null || value < 0) {
          return 'Leave allowances must be zero or more hours.';
        }
      }
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_settingsDirty) {
        await ref.read(settingsRepositoryProvider).saveSettings(_draft);
      }
      if (_allowanceTouched) {
        await ref
            .read(leaveRepositoryProvider)
            .saveAllowance(
              LeaveAllowance(
                year: _year,
                vacationHours: _parseNumber(_vacation.text)!,
                rndHours: _parseNumber(_rnd.text)!,
                carryOverHours: _parseNumber(_carryOver.text)!,
              ),
            );
      }
      if (!mounted) return;
      setState(() {
        _saved = _draft;
        _allowanceTouched = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Settings saved.')));
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsStreamProvider);
    final allowanceAsync = ref.watch(leaveAllowanceProvider(_year));

    final loading = _saved == null || !_allowanceLoaded;
    final error = settingsAsync.error ?? allowanceAsync.error;

    return Container(
      color: themed(const Color(0xFFF7F8FC)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Header(),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 760;
                    final card = error != null
                        ? _Card(
                            child: Text(
                              'Could not load settings: $error',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        : loading
                        ? const _Card(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          )
                        : _buildSection(wide);
                    final nav = _SectionNav(
                      selected: _section,
                      vertical: wide,
                      onSelected: (section) =>
                          setState(() => _section = section),
                    );
                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [nav, const SizedBox(height: 16), card],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 180, child: nav),
                        const SizedBox(width: 24),
                        Expanded(child: card),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection(bool wide) {
    final rows = switch (_section) {
      _Section.profile => [const _ProfileRows()],
      _Section.schedule => _scheduleRows(),
      _Section.reminders => _reminderRows(),
      _Section.leave => _leaveRows(),
      _Section.budgets => [const BudgetSettings()],
      _Section.preferences => _preferenceRows(),
    };
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _section.title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: _ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _section.subtitle,
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: _border),
          ...rows,
          // Profile and Budgets save straight away; the rest is a draft.
          if (_section != _Section.profile && _section != _Section.budgets)
            _footer(),
        ],
      ),
    );
  }

  Widget _footer() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            Text(_error!, style: TextStyle(color: _danger, fontSize: 12)),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  _dirty ? 'You have unsaved changes' : 'All changes saved',
                  style: TextStyle(
                    fontSize: 11,
                    color: _dirty ? _ink : _muted,
                    fontWeight: _dirty ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (_dirty && !_saving)
                TextButton(onPressed: _discard, child: const Text('Discard')),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _dirty && !_saving ? _save : null,
                icon: _saving
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check, size: 16),
                label: const Text('Save changes'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _scheduleRows() => [
    _SettingRow(
      title: 'Working days per week',
      subtitle: 'Choose the days you usually work',
      control: Wrap(
        spacing: 6,
        children: [
          for (var weekday = 1; weekday <= 7; weekday++)
            _DayToggle(
              letter: _weekdayLetters[weekday - 1],
              tooltip: MaterialLocalizations.of(
                context,
              ).narrowWeekdays[weekday % 7],
              selected: _draft.workingDays.contains(weekday),
              onTap: () {
                final days = {..._draft.workingDays};
                days.contains(weekday)
                    ? days.remove(weekday)
                    : days.add(weekday);
                _updateSchedule(workingDays: days);
              },
            ),
        ],
      ),
    ),
    _SettingRow(
      title: 'Hours per day',
      subtitle: 'Your standard workday length',
      control: _NumberField(
        controller: _hoursPerDay,
        suffix: 'hours',
        onChanged: (text) {
          final value = double.tryParse(text.trim().replaceAll(',', '.'));
          if (value != null && value > 0) _updateSchedule(hoursPerDay: value);
          setState(() {});
        },
      ),
    ),
    _SettingRow(
      title: 'Expected hours per week',
      subtitle: 'Follows your schedule unless you change it',
      control: _NumberField(
        controller: _weeklyHours,
        suffix: 'hours',
        onChanged: (text) {
          final value = double.tryParse(text.trim().replaceAll(',', '.'));
          if (value != null) {
            setState(() => _draft = _draft.copyWith(weeklyHours: value));
          }
        },
      ),
    ),
    _SettingRow(
      title: 'Public holidays',
      subtitle: _holidaySummary(),
      control: OutlinedButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => ManageHolidaysDialog(initialYear: _year),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: _ink,
          side: BorderSide(color: _border),
        ),
        child: const Text('Manage holidays'),
      ),
    ),
  ];

  String _holidaySummary() {
    final count = ref.watch(publicHolidayDatesProvider(_year)).length;
    return count == 0
        ? 'Days automatically excluded from expected hours'
        : '$count holiday${count == 1 ? '' : 's'} in $_year, excluded '
              'from expected hours';
  }

  List<Widget> _reminderRows() {
    final time = TimeOfDay(
      hour: _draft.reminderMinute ~/ 60,
      minute: _draft.reminderMinute % 60,
    );
    return [
      _SettingRow(
        title: 'Daily time reminder',
        subtitle: 'Get a gentle nudge to log your hours',
        compactControl: true,
        control: Switch(
          value: _draft.reminderEnabled,
          activeTrackColor: _purple,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(reminderEnabled: value)),
        ),
      ),
      _SettingRow(
        title: 'Reminder time',
        subtitle: 'From this time: a banner in the app and a push notification',
        control: OutlinedButton.icon(
          onPressed: _draft.reminderEnabled
              ? () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: time,
                  );
                  if (picked != null) {
                    setState(
                      () => _draft = _draft.copyWith(
                        reminderMinute: picked.hour * 60 + picked.minute,
                      ),
                    );
                  }
                }
              : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: _ink,
            side: BorderSide(color: _border),
          ),
          icon: const Icon(Icons.schedule, size: 16),
          label: Text(time.format(context)),
        ),
      ),
      _SettingRow(
        title: 'Working days only',
        subtitle: 'Skip days outside your working schedule',
        compactControl: true,
        control: Switch(
          value: _draft.reminderWorkingDaysOnly,
          activeTrackColor: _purple,
          onChanged: _draft.reminderEnabled
              ? (value) => setState(
                  () =>
                      _draft = _draft.copyWith(reminderWorkingDaysOnly: value),
                )
              : null,
        ),
      ),
      const _PushRow(),
      const Padding(
        padding: EdgeInsets.only(top: 16),
        child: _InfoBox(
          icon: Icons.notifications_none,
          text:
              'Push notifications come at the end of working days that '
              'aren’t public holidays or leave, when nothing is logged yet. '
              'On the last workday of the month they also remind you to '
              'generate your timesheet, and once a week about expenses with '
              'a receipt that weren’t emailed yet. Turn on the daily reminder '
              'and save for them to be sent.',
        ),
      ),
    ];
  }

  List<Widget> _leaveRows() {
    void touched(String _) => setState(() => _allowanceTouched = true);
    return [
      _SettingRow(
        title: 'Vacation allowance · $_year',
        subtitle: 'Annual allowance in hours',
        control: _NumberField(
          controller: _vacation,
          suffix: 'h',
          onChanged: touched,
        ),
      ),
      _SettingRow(
        title: 'R&D allowance · $_year',
        subtitle: 'Annual allowance in hours',
        control: _NumberField(
          controller: _rnd,
          suffix: 'h',
          onChanged: touched,
        ),
      ),
      _SettingRow(
        title: 'Carry-over from ${_year - 1}',
        subtitle: 'Added to this year’s vacation allowance',
        control: _NumberField(
          controller: _carryOver,
          suffix: 'h',
          onChanged: touched,
        ),
      ),
      if (_savedAllowance == null)
        const Padding(
          padding: EdgeInsets.only(top: 16),
          child: _InfoBox(
            icon: Icons.info_outline,
            text: 'No allowance set for this year yet.',
          ),
        ),
    ];
  }

  List<Widget> _preferenceRows() {
    final today = DateTime.now();
    return [
      _SettingRow(
        title: 'Theme',
        subtitle: 'Light or dark colors',
        control: _Dropdown<ThemePreference>(
          value: _draft.theme,
          items: {
            for (final theme in ThemePreference.values) theme: theme.label,
          },
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(theme: value)),
        ),
      ),
      _SettingRow(
        title: 'Date format',
        subtitle: 'Used for full dates, like the one in the top bar',
        control: _Dropdown<DateDisplayFormat>(
          value: _draft.dateFormat,
          items: {
            for (final format in DateDisplayFormat.values)
              format: format.format(today),
          },
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(dateFormat: value)),
        ),
      ),
      _SettingRow(
        title: 'Time format',
        subtitle: 'How times are displayed',
        control: _Dropdown<bool>(
          value: _draft.use24HourClock,
          items: const {false: '12-hour', true: '24-hour'},
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(use24HourClock: value)),
        ),
      ),
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'WORKSPACE  /  SETTINGS',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: _subtle,
        ),
      ),
      SizedBox(height: 14),
      Text(
        'Settings',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: _ink,
        ),
      ),
      SizedBox(height: 6),
      Text(
        'Make Tempo work the way you do.',
        style: TextStyle(fontSize: 13, color: _muted),
      ),
    ],
  );
}

class _SectionNav extends StatelessWidget {
  const _SectionNav({
    required this.selected,
    required this.vertical,
    required this.onSelected,
  });

  final _Section selected;
  final bool vertical;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final section in _Section.values)
        Padding(
          padding: vertical
              ? const EdgeInsets.only(bottom: 4)
              : const EdgeInsets.only(right: 6),
          child: Material(
            color: section == selected ? _lavender : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onSelected(section),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child: Text(
                  section.title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: section == selected
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: section == selected ? _purple : _muted,
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
    if (vertical) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: items),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: themed(Colors.white),
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

/// Push notifications on this device: status, and a button to turn them
/// on (browsers only show the permission prompt after a click).
class _PushRow extends ConsumerStatefulWidget {
  const _PushRow();

  @override
  ConsumerState<_PushRow> createState() => _PushRowState();
}

class _PushRowState extends ConsumerState<_PushRow> {
  bool _busy = false;

  Future<void> _run(
    Future<Object?> Function(PushRegistration push) action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action(ref.read(pushRegistrationProvider));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not change notifications: $error')),
      );
    } finally {
      ref.invalidate(pushStatusProvider);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(pushStatusProvider);
    final subtitle = switch (status.valueOrNull) {
      null => 'Checking this device…',
      PushStatus.enabled => 'On for this device',
      PushStatus.notRegistered =>
        'Get the reminder on this device, even '
            'when Tempo is closed',
      PushStatus.denied =>
        'Blocked: allow notifications for Tempo in your '
            'browser or system settings',
      PushStatus.unsupported => 'Not available on this device',
    };
    final Widget control = switch (status.valueOrNull) {
      PushStatus.enabled => OutlinedButton(
        onPressed: _busy ? null : () => _run((push) => push.disable()),
        style: OutlinedButton.styleFrom(
          foregroundColor: _ink,
          side: BorderSide(color: _border),
        ),
        child: const Text('Turn off'),
      ),
      PushStatus.notRegistered => FilledButton.icon(
        onPressed: _busy ? null : () => _run((push) => push.enable()),
        icon: const Icon(Icons.notifications_active_outlined, size: 16),
        label: const Text('Turn on'),
      ),
      _ => const SizedBox.shrink(),
    };
    return _SettingRow(
      title: 'Push notifications',
      subtitle: subtitle,
      control: control,
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    required this.subtitle,
    required this.control,
    this.compactControl = false,
  });

  final String title;
  final String subtitle;
  final Widget control;

  /// Small controls (like switches) stay beside the text on narrow screens.
  final bool compactControl;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(fontSize: 11, color: _muted)),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!compactControl && constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 12), control],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              control,
            ],
          );
        },
      ),
    );
  }
}

class _DayToggle extends StatelessWidget {
  const _DayToggle({
    required this.letter,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: selected ? _lavender : themed(Colors.white),
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: selected ? themed(const Color(0xFFD9D4FB)) : _border,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: Text(
              letter,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: selected ? _purple : _subtle,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.suffix,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String suffix;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 140,
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      style: const TextStyle(fontSize: 12),
      decoration: InputDecoration(
        isDense: true,
        hintText: '0',
        suffixText: suffix,
        suffixStyle: TextStyle(fontSize: 11, color: _muted),
      ),
    ),
  );
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 180,
    child: DropdownButtonFormField<T>(
      initialValue: value,
      isDense: true,
      style: TextStyle(fontSize: 12, color: _ink),
      items: [
        for (final entry in items.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    ),
  );
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: themed(const Color(0xFFFAF9FF)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: _purple),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 11, color: _muted)),
        ),
      ],
    ),
  );
}

class _ProfileRows extends ConsumerWidget {
  const _ProfileRows();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final User? user = ref.watch(authStateProvider).valueOrNull;
    final name = user?.displayName?.trim();
    final email = user?.email;
    final initials = (name == null || name.isEmpty ? (email ?? '?') : name)
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final photo = user?.photoURL;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: themed(const Color(0xFFE9EAFE)),
                foregroundImage: photo == null ? null : NetworkImage(photo),
                child: Text(
                  initials,
                  style: TextStyle(fontWeight: FontWeight.w700, color: _purple),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null || name.isEmpty ? 'Personal account' : name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    if (email != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        email,
                        style: TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: _border),
        _SettingRow(
          title: 'Sign-in',
          subtitle:
              'Signed in with Google. Your name and photo come from '
              'your Google account.',
          control: OutlinedButton.icon(
            onPressed: () => ref.read(authServiceProvider).signOut(),
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              side: BorderSide(color: _border),
            ),
            icon: const Icon(Icons.logout, size: 16),
            label: const Text('Sign out'),
          ),
        ),
      ],
    );
  }
}
