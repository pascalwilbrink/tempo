import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/client_providers.dart';
import '../domain/client.dart';

class ClientsPage extends ConsumerStatefulWidget {
  const ClientsPage({super.key});

  @override
  ConsumerState<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends ConsumerState<ClientsPage> {
  String _search = '';

  Future<void> _addClient() async {
    final name = TextEditingController();
    final notes = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add client'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Client name',
                  hintText: 'e.g. Acme Inc.',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notes,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description / notes',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add client'),
          ),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      try {
        await ref
            .read(clientRepositoryProvider)
            .create(name: name.text, notes: notes.text);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not create client: $error')),
          );
        }
      }
    }
    name.dispose();
    notes.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clients = ref.watch(clientsProvider);
    final theme = Theme.of(context);
    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const _Breadcrumb(),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Clients',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF20222D),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Relationships, engagements, and time spent.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF858A9B)),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.calendar_month_outlined, size: 17),
                label: const Text('This month'),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'One place for every client and engagement.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
                ),
              ),
              FilledButton.icon(
                onPressed: _addClient,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add client'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFE6E8EF)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextField(
                        onChanged: (value) =>
                            setState(() => _search = value.toLowerCase()),
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Search clients',
                          prefixIcon: Icon(Icons.search, size: 19),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(8)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.filter_list, size: 17),
                      label: const Text('All clients'),
                    ),
                  ],
                ),
                const Divider(height: 22),
                clients.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, stack) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Unable to load clients: $error'),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (client) =>
                              client.name.toLowerCase().contains(_search) ||
                              (client.notes ?? '').toLowerCase().contains(
                                _search,
                              ),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 44,
                          horizontal: 12,
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.people_outline,
                              size: 36,
                              color: Color(0xFFA5A9B7),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              items.isEmpty
                                  ? 'No clients yet'
                                  : 'No matching clients',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              items.isEmpty
                                  ? 'Add your first client to start organizing your work.'
                                  : 'Try a different search term.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF9296A4),
                              ),
                            ),
                            if (items.isEmpty) ...[
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: _addClient,
                                icon: const Icon(Icons.add),
                                label: const Text('Add your first client'),
                              ),
                            ],
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final client in filtered)
                          _ClientRow(
                            client: client,
                            onDelete: () => _deleteClient(client),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteClient(Client client) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete client?'),
        content: Text('This will permanently delete “${client.name}”.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(clientRepositoryProvider).delete(client.id);
    }
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb();
  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Text(
        'WORKSPACE',
        style: TextStyle(
          fontSize: 9,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Color(0xFFA0A4B1),
        ),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Text('/', style: TextStyle(color: Color(0xFFB7BBC5))),
      ),
      Text(
        'CLIENTS',
        style: TextStyle(
          fontSize: 9,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Color(0xFFA0A4B1),
        ),
      ),
    ],
  );
}

class _ClientRow extends StatelessWidget {
  const _ClientRow({required this.client, required this.onDelete});
  final Client client;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final initials = client.name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.isEmpty ? '' : part[0].toUpperCase())
        .join();
    return Container(
      constraints: const BoxConstraints(minHeight: 76),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEDEEF3))),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFEFEDFF),
            child: Text(
              initials,
              style: const TextStyle(
                color: Color(0xFF6254E8),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  client.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF252733),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  client.notes ?? 'No description',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF9A9EAB),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Delete client',
            onPressed: onDelete,
            icon: const Icon(
              Icons.delete_outline,
              size: 18,
              color: Color(0xFF999EAC),
            ),
          ),
          const Icon(Icons.chevron_right, color: Color(0xFF9A9EAB)),
        ],
      ),
    );
  }
}
