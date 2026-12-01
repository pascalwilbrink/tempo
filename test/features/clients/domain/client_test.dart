import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client.dart';

void main() {
  group('Client', () {
    test('stores the client identity and details', () {
      final createdAt = DateTime.utc(2026, 12, 1, 10);
      final updatedAt = DateTime.utc(2026, 12, 1, 11);

      final client = Client(
        id: 'client-1',
        name: 'Acme',
        notes: 'Primary contact',
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

      expect(client.id, 'client-1');
      expect(client.name, 'Acme');
      expect(client.notes, 'Primary contact');
      expect(client.createdAt, createdAt);
      expect(client.updatedAt, updatedAt);
    });
  });
}
