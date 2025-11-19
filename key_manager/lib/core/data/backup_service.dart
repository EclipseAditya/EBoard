import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../crypto/identity_service.dart';
import 'contacts_store.dart';

class BackupService {
  final IdentityService identityService;
  final ContactsStore contactsStore;
  BackupService(this.identityService, this.contactsStore);

  static const _ver = 1;

  Future<String> export(String passphrase) async {
    final id = await identityService.load();
    if (id == null) {
      throw StateError('No identity');
    }
    final contacts = await contactsStore.list();

    final payload = {
      'identity': {
        'pub': id.publicKeyB64,
        'fp': id.fingerprint,
        'createdAt': id.createdAt.toIso8601String(),
        // include private key
        'priv': await _readPriv(identityService),
      },
      'contacts': contacts.map((c) => c.toJson()).toList(),
    };

    final salt = _random(16);
    final nonce = _random(12);
    final key = await _deriveKey(passphrase, salt, 200000);

    final aead = AesGcm.with256bits();
    final box = await aead.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      nonce: nonce,
      aad: utf8.encode(jsonEncode({'ver': _ver, 'kdf': 'PBKDF2-HMAC-SHA256', 'iter': 200000})),
    );

    final out = {
      'ver': _ver,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iter': 200000,
      'salt': base64UrlEncode(salt),
      'nonce': base64UrlEncode(nonce),
      'ct': base64UrlEncode(box.cipherText),
      'tag': base64UrlEncode(box.mac.bytes),
    };
    return base64UrlEncode(utf8.encode(jsonEncode(out)));
  }

  Future<bool> import(String passphrase, String blob) async {
    final doc = jsonDecode(utf8.decode(base64Url.decode(_pad(blob)))) as Map<String, dynamic>;
    if (doc['ver'] != _ver) {
      throw const FormatException('E-VER-UNSUPPORTED');
    }
    final iter = (doc['iter'] as num).toInt();
    final salt = base64Url.decode(_pad(doc['salt'] as String));
    final nonce = base64Url.decode(_pad(doc['nonce'] as String));
    final ct = base64Url.decode(_pad(doc['ct'] as String));
    final tag = base64Url.decode(_pad(doc['tag'] as String));

    final key = await _deriveKey(passphrase, salt, iter);
    final aead = AesGcm.with256bits();
    final box = SecretBox(ct, nonce: nonce, mac: Mac(tag));
    final aad = utf8.encode(jsonEncode({'ver': _ver, 'kdf': 'PBKDF2-HMAC-SHA256', 'iter': iter}));
    final pt = await aead.decrypt(box, secretKey: key, aad: aad);
    final payload = jsonDecode(utf8.decode(pt)) as Map<String, dynamic>;

    // Restore identity
    final id = payload['identity'] as Map<String, dynamic>;
    await identityService.restoreIdentity(
      privB64: id['priv'] as String,
      pubB64: id['pub'] as String,
      fingerprint: id['fp'] as String,
      createdAtIso: id['createdAt'] as String,
    );

    // Restore contacts
    final list = (payload['contacts'] as List<dynamic>).map((e) => Contact.fromJson(e as Map<String, dynamic>));
    for (final c in list) {
      await contactsStore.upsert(c);
    }
    return true;
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt, int iter) async {
    final pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iter, bits: 256);
    return pbkdf2.deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);
  }

  Uint8List _random(int n) {
    final r = Random.secure();
    final b = Uint8List(n);
    for (var i = 0; i < n; i++) b[i] = r.nextInt(256);
    return b;
  }
}

Future<String> _readPriv(IdentityService svc) async {
  // Access private method's stored value via public loadKeyPair
  final kp = await svc.loadKeyPair();
  final priv = await kp.extractPrivateKeyBytes();
  return base64UrlEncode(priv);
}


String _pad(String s) {
  final r = s.length % 4;
  return r == 0 ? s : s + '=' * (4 - r);
}
