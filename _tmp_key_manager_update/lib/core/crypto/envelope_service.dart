import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'identity_service.dart';

class EnvelopeResult {
  final String envelope; // base64url(JSON)
  final String algorithm; // e.g., X25519+XChaCha20-Poly1305
  EnvelopeResult(this.envelope, this.algorithm);
}

class EnvelopeService {
  static const int version = 1;
  static const String infoLabel = 'E2E-v1';

  final IdentityService identityService;
  EnvelopeService(this.identityService);

  Future<EnvelopeResult> encryptText({
    required String recipientPublicKeyB64,
    required String plaintext,
    bool forceAesGcmForTests = false,
  }) async {
    _validateRecipientKey(recipientPublicKeyB64);
    if (plaintext.isEmpty) {
      throw const FormatException('E-PLAINTEXT-EMPTY');
    }
    final sender = await identityService.load() ?? await identityService.generateIfMissing();

    // Parse recipient public key
    final recipientPubBytes = base64Url.decode(_padBase64(recipientPublicKeyB64));
    final recipientPublicKey = SimplePublicKey(recipientPubBytes, type: KeyPairType.x25519);

    // Generate ephemeral
    final x25519 = X25519();
    final eph = await x25519.newKeyPair();
    final ephPub = await eph.extractPublicKey();

    // ECDH
    final shared = await x25519.sharedSecretKey(keyPair: eph, remotePublicKey: recipientPublicKey);

    // HKDF-SHA256
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    // Use ephemeral public key bytes as HKDF salt (non-empty, stable for this message)
    final derived = await hkdf.deriveKey(
      secretKey: shared,
      nonce: ephPub.bytes,
      info: utf8.encode(infoLabel),
    );

    // Prefer XChaCha20-Poly1305, fallback AES-GCM
    SecretBox? box;
    String? alg;
    Uint8List? nonce;
    if (!forceAesGcmForTests) {
      try {
        final aead = Xchacha20.poly1305Aead();
        nonce = Uint8List(24);
        _fillRandom(nonce);
        box = await aead.encrypt(
          utf8.encode(plaintext),
          secretKey: derived,
          nonce: nonce,
          aad: _aadBytes(
            version: version,
            alg: 'X25519+XChaCha20-Poly1305',
            sender: sender.fingerprint,
            ephB64: base64UrlEncode(ephPub.bytes),
            nonceB64: base64UrlEncode(nonce),
          ),
        );
        alg = 'X25519+XChaCha20-Poly1305';
      } catch (_) {
        // fallthrough to AES-GCM below
      }
    }

    if (alg != 'X25519+XChaCha20-Poly1305') {
      final aead = AesGcm.with256bits();
      nonce = Uint8List(12);
      _fillRandom(nonce);
      box = await aead.encrypt(
        utf8.encode(plaintext),
        secretKey: derived,
        nonce: nonce,
        aad: _aadBytes(
          version: version,
          alg: 'X25519+AES-GCM',
          sender: sender.fingerprint,
          ephB64: base64UrlEncode(ephPub.bytes),
          nonceB64: base64UrlEncode(nonce),
        ),
      );
      alg = 'X25519+AES-GCM';
    }

    // Non-null assertions after ensuring algorithm selected
    final _alg = alg!;
    final _nonce = nonce!;
    final _box = box!;

    final headerAad = _aadJson(
      version: version,
      alg: _alg,
      sender: sender.fingerprint,
      ephB64: base64UrlEncode(ephPub.bytes),
      nonceB64: base64UrlEncode(_nonce),
    );

    final env = {
      'ver': version,
      'alg': _alg,
      'sender': sender.fingerprint,
      'eph': base64UrlEncode(ephPub.bytes),
      'nonce': base64UrlEncode(_nonce),
      'aad': base64UrlEncode(utf8.encode(headerAad)),
      'ct': base64UrlEncode(_box.cipherText),
      'tag': base64UrlEncode(_box.mac.bytes),
    };

    final jsonBytes = utf8.encode(jsonEncode(env));
    final out = base64UrlEncode(jsonBytes);
    return EnvelopeResult(out, _alg);
  }

  Future<String> decryptText({
    required String envelope,
  }) async {
    // Decode envelope
    final decoded = base64Url.decode(_padBase64(envelope));
    final env = jsonDecode(utf8.decode(decoded)) as Map<String, dynamic>;

    final ver = env['ver'];
    if (ver != version) {
      throw const FormatException('E-VER-UNSUPPORTED');
    }

    final alg = env['alg'] as String;
    final ephB64 = env['eph'] as String;
    final nonceB64 = env['nonce'] as String;
    final ctB64 = env['ct'] as String;
    final tagB64 = env['tag'] as String;

    if (ctB64.isEmpty || tagB64.isEmpty) {
      throw const FormatException('E-ENVELOPE-EMPTY');
    }

    final ephPub = SimplePublicKey(base64Url.decode(_padBase64(ephB64)), type: KeyPairType.x25519);
    final nonce = base64Url.decode(_padBase64(nonceB64));
    final ct = base64Url.decode(_padBase64(ctB64));
    final tag = base64Url.decode(_padBase64(tagB64));

    // Load identity private key (throws if missing)
    final keyPair = await identityService.loadKeyPair();

    // ECDH + HKDF
    final x25519 = X25519();
    final shared = await x25519.sharedSecretKey(keyPair: keyPair, remotePublicKey: ephPub);
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    // Use ephemeral public key bytes from envelope as salt
    final derived = await hkdf.deriveKey(
      secretKey: shared,
      nonce: ephPub.bytes,
      info: utf8.encode(infoLabel),
    );

    // Select AEAD based on alg
    Mac mac = Mac(tag);

    final aad = _aadBytes(
      version: version,
      alg: alg,
      sender: env['sender'] as String,
      ephB64: ephB64,
      nonceB64: nonceB64,
    );

    List<int> plaintext;
    if (alg == 'X25519+XChaCha20-Poly1305') {
      final aead = Xchacha20.poly1305Aead();
      final box = SecretBox(ct, nonce: nonce, mac: mac);
      plaintext = await aead.decrypt(box, secretKey: derived, aad: aad);
    } else if (alg == 'X25519+AES-GCM') {
      final aead = AesGcm.with256bits();
      final box = SecretBox(ct, nonce: nonce, mac: mac);
      plaintext = await aead.decrypt(box, secretKey: derived, aad: aad);
    } else {
      throw const FormatException('E-ALG-UNSUPPORTED');
    }

    return utf8.decode(plaintext);
  }

  static String _aadJson({required int version, required String alg, required String sender, required String ephB64, required String nonceB64}) {
    // Canonical JSON with ordered keys
    final map = {
      'ver': version,
      'alg': alg,
      'sender': sender,
      'eph': ephB64,
      'nonce': nonceB64,
    };
    return jsonEncode(map);
  }

  static List<int> _aadBytes({required int version, required String alg, required String sender, required String ephB64, required String nonceB64}) {
    return utf8.encode(_aadJson(version: version, alg: alg, sender: sender, ephB64: ephB64, nonceB64: nonceB64));
  }

  static String _padBase64(String s) {
    // base64Url decoder in Dart expects padding sometimes; normalize by adding '='
    final rem = s.length % 4;
    if (rem == 0) return s;
    return s + '=' * (4 - rem);
  }

  static void _fillRandom(Uint8List bytes) {
    final rnd = Random.secure();
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rnd.nextInt(256);
    }
  }

  static void _validateRecipientKey(String b64) {
    if (b64.trim().isEmpty) {
      throw const FormatException('E-RECIPIENT-EMPTY');
    }
    final padded = _padBase64(b64.trim());
    late Uint8List decoded;
    try {
      decoded = Uint8List.fromList(base64Url.decode(padded));
    } catch (_) {
      throw const FormatException('E-RECIPIENT-NOT-BASE64URL');
    }
    if (decoded.length != 32) {
      throw FormatException('E-RECIPIENT-LEN-${decoded.length}');
    }
  }
}
