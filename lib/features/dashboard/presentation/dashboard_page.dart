import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const _Breadcrumb(label: 'DASHBOARD'),
          const SizedBox(height: 18),
          Text(
            'Welcome back',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF20222D),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Here’s your work at a glance. Let’s make today count.',
            style: TextStyle(fontSize: 13, color: Color(0xFF858A9B)),
          ),
          const SizedBox(height: 26),
          LayoutBuilder(
            builder: (context, constraints) {
              final count = constraints.maxWidth > 1000
                  ? 4
                  : constraints.maxWidth > 620
                  ? 2
                  : 1;
              return GridView.count(
                crossAxisCount: count,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: count == 4 ? 1.75 : 2.4,
                children: const [
                  _MetricCard(
                    icon: Icons.schedule,
                    title: 'Hours this month',
                    value: '—',
                    foot: 'No time entries yet',
                    tint: Color(0xFFEFEDFF),
                    accent: Color(0xFF6254E8),
                  ),
                  _MetricCard(
                    icon: Icons.monitor_heart_outlined,
                    title: 'Hours this year',
                    value: '—',
                    foot: 'Across your clients',
                    tint: Color(0xFFEAF1FF),
                    accent: Color(0xFF5682D9),
                  ),
                  _MetricCard(
                    icon: Icons.bolt,
                    title: 'Overtime balance',
                    value: '—',
                    foot: 'Set your work schedule',
                    tint: Color(0xFFFFF3E7),
                    accent: Color(0xFFD9943F),
                  ),
                  _MetricCard(
                    icon: Icons.calendar_month,
                    title: 'Vacation remaining',
                    value: '—',
                    foot: 'Configure your allowance',
                    tint: Color(0xFFEAF6EF),
                    accent: Color(0xFF58A47A),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 900;
              const week = _Panel(child: _WeekChart());
              const today = _Panel(child: _TodayPanel());
              if (stacked) {
                return const Column(
                  children: [week, SizedBox(height: 16), today],
                );
              }
              return const Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 7, child: week),
                  SizedBox(width: 16),
                  Expanded(flex: 4, child: today),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 900;
              const hours = _Panel(child: _HoursPanel());
              const distribution = _Panel(child: _DistributionPanel());
              if (stacked) {
                return const Column(
                  children: [hours, SizedBox(height: 16), distribution],
                );
              }
              return const Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 7, child: hours),
                  SizedBox(width: 16),
                  Expanded(flex: 4, child: distribution),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Text(
        'WORKSPACE',
        style: TextStyle(
          fontSize: 9,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Color(0xFFA0A4B1),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Text('/', style: TextStyle(color: Color(0xFFB7BBC5))),
      ),
      Text(
        label,
        style: const TextStyle(
          fontSize: 9,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Color(0xFFA0A4B1),
        ),
      ),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.foot,
    required this.tint,
    required this.accent,
  });
  final IconData icon;
  final String title;
  final String value;
  final String foot;
  final Color tint;
  final Color accent;
  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: accent, size: 18),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: const TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: Color(0xFF20222D),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          foot,
          style: const TextStyle(fontSize: 10, color: Color(0xFFA0A4B1)),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFE6E8EF)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class _WeekChart extends StatelessWidget {
  const _WeekChart();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'This week',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 5),
      const Text(
        'Your registered hours, by day',
        style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
      ),
      const SizedBox(height: 24),
      const Text(
        '— h',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 16),
      SizedBox(
        height: 125,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      color: const Color(0xFFEDEEF3),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 4,
                      width: 28,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCD9FB),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      day,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF858A9B),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _TodayPanel extends StatelessWidget {
  const _TodayPanel();
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 250,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today’s overview',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
          style: const TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
        ),
        const SizedBox(height: 24),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '0.0',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            ),
            SizedBox(width: 8),
            Padding(
              padding: EdgeInsets.only(bottom: 5),
              child: Text(
                'hours logged',
                style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'No hours registered yet.',
          style: TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
        ),
        const Spacer(),
        const SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: null,
            child: Text('Register today’s hours'),
          ),
        ),
      ],
    ),
  );
}

class _HoursPanel extends StatelessWidget {
  const _HoursPanel();
  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 245,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hours overview',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 6),
        Text(
          'Actual hours vs your monthly target',
          style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
        ),
        Spacer(),
        Center(
          child: Text(
            'Your hours overview will appear here once you log time.',
            style: TextStyle(fontSize: 11, color: Color(0xFF9A9EAB)),
          ),
        ),
        Spacer(),
      ],
    ),
  );
}

class _DistributionPanel extends StatelessWidget {
  const _DistributionPanel();
  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 245,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Time distribution',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 6),
        Text(
          'Where your time goes this month',
          style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
        ),
        Spacer(),
        Center(
          child: Icon(
            Icons.pie_chart_outline,
            size: 54,
            color: Color(0xFFDCD9FB),
          ),
        ),
        SizedBox(height: 8),
        Center(
          child: Text(
            'No time entries to show yet',
            style: TextStyle(fontSize: 11, color: Color(0xFF9A9EAB)),
          ),
        ),
        Spacer(),
      ],
    ),
  );
}
