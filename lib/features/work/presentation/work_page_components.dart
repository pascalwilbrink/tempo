import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

const _ink = Color(0xFF20222D);
const _muted = Color(0xFF858A9B);
const _purple = Color(0xFF5A4BE5);
const _border = Color(0xFFE6E8EF);

class WorkPageHeader extends StatelessWidget {
  const WorkPageHeader({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
    required this.icon,
    super.key,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.7,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(subtitle, style: const TextStyle(fontSize: 13, color: _muted)),
          ],
        );
        final action = FilledButton.icon(
          onPressed: onAction,
          icon: Icon(icon, size: 18),
          label: Text(actionLabel),
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [heading, const SizedBox(height: 16), action],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            action,
          ],
        );
      },
    );
  }
}

class WorkTabs extends StatelessWidget {
  const WorkTabs({required this.selected, super.key});
  final int selected;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _WorkTab(
        label: 'Projects',
        selected: selected == 0,
        onTap: () => context.go('/projects'),
      ),
      const SizedBox(width: 8),
      _WorkTab(
        label: 'Assignments',
        selected: selected == 1,
        onTap: () => context.go('/assignments'),
      ),
    ],
  );
}

class _WorkTab extends StatelessWidget {
  const _WorkTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(9),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFEFEDFF) : Colors.white,
        border: Border.all(color: selected ? const Color(0xFFDCD8FF) : _border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? _purple : const Color(0xFF74798A),
        ),
      ),
    ),
  );
}

class WorkStats extends StatelessWidget {
  const WorkStats({required this.items, super.key});
  final List<WorkStat> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 900
          ? 4
          : constraints.maxWidth >= 560
          ? 2
          : 1;
      const spacing = 12.0;
      final cardWidth =
          (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final item in items)
            SizedBox(
              width: cardWidth,
              child: _WorkStatCard(stat: item),
            ),
        ],
      );
    },
  );
}

class WorkStat {
  const WorkStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
    required this.background,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color tint;
  final Color background;
}

class _WorkStatCard extends StatelessWidget {
  const _WorkStatCard({required this.stat});
  final WorkStat stat;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: stat.background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(stat.icon, size: 19, color: stat.tint),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stat.label,
                style: const TextStyle(fontSize: 11, color: _muted),
              ),
              const SizedBox(height: 3),
              Text(
                stat.value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class WorkListPanel extends StatelessWidget {
  const WorkListPanel({
    required this.searchHint,
    required this.search,
    required this.onSearchChanged,
    required this.showArchived,
    required this.onArchivedChanged,
    required this.resultCount,
    required this.child,
    super.key,
  });
  final String searchHint;
  final String search;
  final ValueChanged<String> onSearchChanged;
  final bool showArchived;
  final ValueChanged<bool> onArchivedChanged;
  final int resultCount;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final searchField = SizedBox(
              width: constraints.maxWidth < 520 ? constraints.maxWidth : 340,
              child: TextField(
                onChanged: onSearchChanged,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: searchHint,
                  prefixIcon: const Icon(Icons.search, size: 19),
                  suffixIcon: search.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () => onSearchChanged(''),
                          icon: const Icon(Icons.close, size: 17),
                        ),
                ),
              ),
            );
            final archived = FilterChip(
              avatar: const Icon(Icons.archive_outlined, size: 16),
              label: const Text('Archived'),
              selected: showArchived,
              onSelected: onArchivedChanged,
            );
            if (constraints.maxWidth < 520) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [searchField, const SizedBox(height: 10), archived],
              );
            }
            return Row(children: [searchField, const Spacer(), archived]);
          },
        ),
        const Divider(height: 28),
        Row(
          children: [
            const Text(
              'RESULTS',
              style: TextStyle(
                fontSize: 9,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                color: _muted,
              ),
            ),
            const Spacer(),
            Text(
              resultCount.toString() + (resultCount == 1 ? ' item' : ' items'),
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class WorkEmptyState extends StatelessWidget {
  const WorkEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 16),
    child: Column(
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: const Color(0xFFF1EFFF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, size: 27, color: _purple),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.5, color: _muted),
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.add, size: 17),
            label: Text(actionLabel!),
          ),
        ],
      ],
    ),
  );
}

class WorkBreadcrumb extends StatelessWidget {
  const WorkBreadcrumb({required this.current, super.key});
  final String current;
  @override
  Widget build(BuildContext context) => Text(
    'WORKSPACE  /  $current',
    style: const TextStyle(
      fontSize: 9,
      letterSpacing: 1.1,
      fontWeight: FontWeight.w700,
      color: Color(0xFFA0A4B1),
    ),
  );
}

class WorkLoadingState extends StatelessWidget {
  const WorkLoadingState({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(36),
    child: Center(child: CircularProgressIndicator()),
  );
}
