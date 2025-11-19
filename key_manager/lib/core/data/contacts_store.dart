import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cryptography/cryptography.dart' as crypto;

import '../util/base32.dart';

class Contact {
  final String displayName;
  final String publicKeyB64; // x25519 pub, base64url
  final String fingerprint;
  final DateTime addedAt;

  Contact({
    required this.displayName,
    required this.publicKeyB64,
    required this.fingerprint,
    required this.addedAt,
  });

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'publicKeyB64': publicKeyB64,
        'fingerprint': fingerprint,
        'addedAt': addedAt.toIso8601String(),
      };

  static Contact fromJson(Map<String, dynamic> m) => Contact(
        displayName: m['displayName'] as String,
        publicKeyB64: m['publicKeyB64'] as String,
        fingerprint: m['fingerprint'] as String,
        addedAt: DateTime.parse(m['addedAt'] as String),
      );
}

class ContactsStore {
  static const _kContacts = 'contacts.json';
  final FlutterSecureStorage _secure;
  ContactsStore({FlutterSecureStorage? secure}) : _secure = secure ?? const FlutterSecureStorage();

  Future<List<Contact>> list() async {
    final raw = await _secure.read(key: _kContacts);
    if (raw == null || raw.isEmpty) return [];
    final arr = jsonDecode(raw) as List<dynamic>;
    return arr.map((e) => Contact.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> upsert(Contact c) async {
    final all = await list();
    final idx = all.indexWhere((x) => x.fingerprint == c.fingerprint);
    if (idx >= 0) {
      all[idx] = c;
    } else {
      all.add(c);
    }
    await _secure.write(key: _kContacts, value: jsonEncode(all.map((e) => e.toJson()).toList()));
  }

  static Future<String> computeFingerprint(String publicKeyB64) async {
    final bytes = base64Url.decode(_padBase64(publicKeyB64));
    final hash = await crypto.Sha256().hash(bytes);
    final b32 = base32Encode(Uint8List.fromList(hash.bytes));
    return groupEvery(b32, 4);
  }
}

String _padBase64(String s) {
  final rem = s.length % 4;
  if (rem == 0) return s;
  return s + '=' * (4 - rem);
}
