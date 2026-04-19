import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../crypto/identity_service.dart';
import '../crypto/envelope_service.dart';
import '../crypto/file_encryption_service.dart';
import '../data/contacts_store.dart';

final identityServiceProvider = Provider<IdentityService>((ref) {
  return IdentityService();
});

/// Loads the stored identity (if any). Call [generateIdentity] to create one.
final identityFutureProvider = FutureProvider<IdentityModel?>((ref) async {
  final svc = ref.read(identityServiceProvider);
  return svc.load();
});

/// Helper to generate identity and refresh the view.
Future<void> generateIdentity(WidgetRef ref) async {
  final svc = ref.read(identityServiceProvider);
  await svc.generateIfMissing();
  ref.invalidate(identityFutureProvider);
}

final envelopeServiceProvider = Provider<EnvelopeService>((ref) {
  final id = ref.read(identityServiceProvider);
  return EnvelopeService(id);
});

final fileEncryptionServiceProvider = Provider<FileEncryptionService>((ref) {
  final id = ref.read(identityServiceProvider);
  return FileEncryptionService(id);
});

// Contacts
final contactsStoreProvider = Provider<ContactsStore>((ref) => ContactsStore());

final contactsListProvider = FutureProvider<List<Contact>>((ref) async {
  final store = ref.read(contactsStoreProvider);
  return store.list();
});

Future<void> saveContact(WidgetRef ref, Contact contact) async {
  final store = ref.read(contactsStoreProvider);
  await store.upsert(contact);
  ref.invalidate(contactsListProvider);
}
