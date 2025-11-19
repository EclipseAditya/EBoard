import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../util/base32.dart';

class IdentityModel {
  final String fingerprint; // grouped base32 of sha256(pubkey)
  final String publicKeyB64; // raw public key bytes base64
  final DateTime createdAt;

  const IdentityModel({
    required this.fingerprint,
    required this.publicKeyB64,
    required this.createdAt,
  });
}

class IdentityService {
  static const _kPrivKey = 'identity.privateKey.b64';
  static const _kPubKey = 'identity.publicKey.b64';
  static const _kFingerprint = 'identity.fingerprint';
  static const _kCreatedAt = 'identity.createdAt';

  final FlutterSecureStorage _secure;
  final X25519 _x25519;
  final Sha256 _sha256;

  IdentityService({
    FlutterSecureStorage? secure,
    X25519? x25519,
    Sha256? sha256,
  })  : _secure = secure ?? const FlutterSecureStorage(),
        _x25519 = x25519 ?? X25519(),
        _sha256 = sha256 ?? Sha256();

  Future<IdentityModel?> load() async {
    final pub = await _secure.read(key: _kPubKey);
    final fp = await _secure.read(key: _kFingerprint);
    final createdAt = await _secure.read(key: _kCreatedAt);
    if (pub == null || fp == null || createdAt == null) return null;
    return IdentityModel(
      fingerprint: fp,
      publicKeyB64: pub,
      createdAt: DateTime.tryParse(createdAt) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Future<IdentityModel> generateIfMissing() async {
    final existing = await load();
    if (existing != null) return existing;
    return await _generateAndStore();
  }

  Future<IdentityModel> _generateAndStore() async {
    final keyPair = await _x25519.newKeyPair();
    final rawPriv = await keyPair.extractPrivateKeyBytes();
    final rawPub = await keyPair.extractPublicKey();
    final pubBytes = rawPub.bytes;

    final hash = await _sha256.hash(pubBytes);
    final b32 = base32Encode(Uint8List.fromList(hash.bytes));
    final fingerprint = groupEvery(b32, 4);

    final pubB64 = base64UrlEncode(pubBytes);
    final privB64 = base64UrlEncode(rawPriv);

    final now = DateTime.now().toUtc();
    await _secure.write(key: _kPrivKey, value: privB64);
    await _secure.write(key: _kPubKey, value: pubB64);
    await _secure.write(key: _kFingerprint, value: fingerprint);
    await _secure.write(key: _kCreatedAt, value: now.toIso8601String());

    return IdentityModel(
      fingerprint: fingerprint,
      publicKeyB64: pubB64,
      createdAt: now,
    );
  }

  Future<SimpleKeyPairData> loadKeyPair() async {
    final pubB64 = await _secure.read(key: _kPubKey);
    final privB64 = await _secure.read(key: _kPrivKey);
    if (pubB64 == null || privB64 == null) {
      throw StateError('Identity missing');
    }
    final pub = base64Url.decode(_padBase64(pubB64));
    final priv = base64Url.decode(_padBase64(privB64));
    return SimpleKeyPairData(
      priv,
      publicKey: SimplePublicKey(pub, type: KeyPairType.x25519),
      type: KeyPairType.x25519,
    );
  }

  Future<void> restoreIdentity({
    required String privB64,
    required String pubB64,
    required String fingerprint,
    required String createdAtIso,
  }) async {
    await _secure.write(key: _kPrivKey, value: privB64);
    await _secure.write(key: _kPubKey, value: pubB64);
    await _secure.write(key: _kFingerprint, value: fingerprint);
    await _secure.write(key: _kCreatedAt, value: createdAtIso);
  }
}

String _padBase64(String s) {
  final rem = s.length % 4;
  if (rem == 0) return s;
  return s + '=' * (4 - rem);
}
