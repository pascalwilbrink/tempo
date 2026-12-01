import 'client.dart';

abstract interface class ClientRepository {
  Stream<List<Client>> watchAll();

  Future<Client?> getById(String id);

  Future<Client> create({
    required String name,
    String? notes,
  });

  Future<void> update(Client client);

  Future<void> delete(String id);
}
