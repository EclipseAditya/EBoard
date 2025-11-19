import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:key_manager/core/crypto/identity_service.dart';
import 'package:key_manager/core/crypto/envelope_service.dart';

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
  test('round-trip encrypt/decrypt (preferred algo or fallback)', () async {
    final identityService = IdentityService(secure: InMemorySecureStorage());
    final id = await identityService.generateIfMissing();
    final envSvc = EnvelopeService(identityService);

    final result = await envSvc.encryptText(recipientPublicKeyB64: id.publicKeyB64, plaintext: 'hello');
    final pt = await envSvc.decryptText(envelope: result.envelope);
    expect(pt, 'hello');
    expect(result.algorithm, anyOf('X25519+XChaCha20-Poly1305', 'X25519+AES-GCM'));
  });

  test('force AES-GCM path', () async {
    final identityService = IdentityService(secure: InMemorySecureStorage());
    final id = await identityService.generateIfMissing();
    final envSvc = EnvelopeService(identityService);

    final result = await envSvc.encryptText(recipientPublicKeyB64: id.publicKeyB64, plaintext: 'data', forceAesGcmForTests: true);
    final pt = await envSvc.decryptText(envelope: result.envelope);
    expect(pt, 'data');
    expect(result.algorithm, 'X25519+AES-GCM');
  });

  test('recipient key validation errors', () async {
    final identityService = IdentityService(secure: InMemorySecureStorage());
    final envSvc = EnvelopeService(identityService);
    expect(
      () => envSvc.encryptText(recipientPublicKeyB64: '', plaintext: 'x'),
      throwsA(predicate((e) => e.toString().contains('E-RECIPIENT-EMPTY'))),
    );
    expect(
      () => envSvc.encryptText(recipientPublicKeyB64: '%%%bad', plaintext: 'x'),
      throwsA(predicate((e) => e.toString().contains('E-RECIPIENT-NOT-BASE64URL'))),
    );
    // 31 bytes (invalid length)
    final shortKey = List<int>.filled(31, 1);
    final shortB64 = base64UrlEncode(shortKey);
    expect(
      () => envSvc.encryptText(recipientPublicKeyB64: shortB64, plaintext: 'x'),
      throwsA(predicate((e) => e.toString().contains('E-RECIPIENT-LEN-31'))),
    );
  });
}
