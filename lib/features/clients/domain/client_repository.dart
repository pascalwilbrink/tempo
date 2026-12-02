import 'client.dart';

abstract interface class ClientRepository {
  Stream<List<Client>> watchAll();

  Future<Client?> getById(String id);

  Future<Client> create({required String name, String? notes, String? email});

  Future<void> update(Client client);

  Future<void> setArchived(String id, bool archived);

  /// Permanently deletes a client. Callers should only offer this for
  /// clients without projects; archive the others.
  Future<void> delete(String id);
}
