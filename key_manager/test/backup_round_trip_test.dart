
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:key_manager/core/crypto/identity_service.dart';
import 'package:key_manager/core/data/contacts_store.dart';
import 'package:key_manager/core/data/backup_service.dart';

class InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> _map = {};
  @override
  Future<String?> read({required String key, IOSOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, WindowsOptions? wOptions, MacOsOptions? mOptions}) async => _map[key];
  @override
  Future<void> write({required String key, required String? value, IOSOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, WindowsOptions? wOptions, MacOsOptions? mOptions}) async {
    if (value == null) {
      _map.remove(key);
    } else {
      _map[key] = value;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('backup export/import restores identity and contacts', () async {
    final memStore = InMemorySecureStorage();
    final idSvc = IdentityService(secure: memStore);
    final contactsStore = ContactsStore(secure: memStore);
    final id = await idSvc.generateIfMissing();

    final c = Contact(
      displayName: 'Alice',
      publicKeyB64: id.publicKeyB64,
      fingerprint: id.fingerprint,
      addedAt: DateTime.now().toUtc(),
    );
    await contactsStore.upsert(c);

    final backupSvc = BackupService(idSvc, contactsStore);
    final blob = await backupSvc.export('pass123');

    // Simulate new app state by creating new services (same underlying storage keys though)
    final memStore2 = InMemorySecureStorage();
    final idSvc2 = IdentityService(secure: memStore2);
    final contactsStore2 = ContactsStore(secure: memStore2);
    final backupSvc2 = BackupService(idSvc2, contactsStore2);
    final ok = await backupSvc2.import('pass123', blob);
    expect(ok, true);

    final restoredId = await idSvc2.load();
    expect(restoredId?.fingerprint, id.fingerprint);

    final list = await contactsStore2.list();
    expect(list.length, 1);
    expect(list.first.displayName, 'Alice');
  });
}
