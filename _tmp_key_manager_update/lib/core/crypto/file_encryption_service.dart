import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as path;

import 'identity_service.dart';

/// Metadata for encrypted files
class FileEncryptionMetadata {
  final int version;
  final String algorithm;
  final String encryptedFileKey; // base64url encoded
  final String originalFilename;
  final String? mimeType;
  final int originalSize;
  final String ephemeralPublicKey; // base64url
  final String nonce; // base64url
  final String sender; // fingerprint

  const FileEncryptionMetadata({
    required this.version,
    required this.algorithm,
    required this.encryptedFileKey,
    required this.originalFilename,
    this.mimeType,
    required this.originalSize,
    required this.ephemeralPublicKey,
    required this.nonce,
    required this.sender,
  });

  Map<String, dynamic> toJson() => {
        'v': version,
        'alg': algorithm,
        'file_key': encryptedFileKey,
        'filename': originalFilename,
        if (mimeType != null) 'mime': mimeType,
        'size': originalSize,
        'eph': ephemeralPublicKey,
        'nonce': nonce,
        'sender': sender,
      };

  factory FileEncryptionMetadata.fromJson(Map<String, dynamic> json) {
    return FileEncryptionMetadata(
      version: json['v'] as int,
      algorithm: json['alg'] as String,
      encryptedFileKey: json['file_key'] as String,
      originalFilename: json['filename'] as String,
      mimeType: json['mime'] as String?,
      originalSize: json['size'] as int,
      ephemeralPublicKey: json['eph'] as String,
      nonce: json['nonce'] as String,
      sender: json['sender'] as String,
    );
  }
}

/// Result of file encryption operation
class FileEncryptionResult {
  final String encryptedFilePath;
  final FileEncryptionMetadata metadata;

  const FileEncryptionResult({
    required this.encryptedFilePath,
    required this.metadata,
  });
}

/// Service for encrypting and decrypting files
class FileEncryptionService {
  static const int version = 1;
  static const String infoLabel = 'E2E-File-v1';
  static const int fileKeyLength = 32; // 256-bit key
  static const int metadataHeaderSize = 4; // 4 bytes for metadata length

  final IdentityService identityService;

  FileEncryptionService(this.identityService);

  /// Encrypt a file for a recipient
  /// Returns path to encrypted file with .e2e extension
  Future<FileEncryptionResult> encryptFile({
    required String sourceFilePath,
    required String recipientPublicKeyB64,
    String? outputDir,
  }) async {
    final sourceFile = File(sourceFilePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Source file not found', sourceFilePath);
    }

    // Parse recipient public key
    final recipientPubBytes = base64Url.decode(_padBase64(recipientPublicKeyB64));
    final recipientPublicKey = SimplePublicKey(recipientPubBytes, type: KeyPairType.x25519);
    
    print('DEBUG ENCRYPT: Recipient public key: $recipientPublicKeyB64');

    // Load sender identity
    final sender = await identityService.load() ?? await identityService.generateIfMissing();
    
    print('DEBUG ENCRYPT: Sender: ${sender.fingerprint}');

    // Generate random file key (FK)
    final fileKey = _generateRandomKey(fileKeyLength);
    
    print('DEBUG ENCRYPT: File key length: ${fileKey.length}');

    // Generate ephemeral key pair for ECDH
    final x25519 = X25519();
    final ephKeyPair = await x25519.newKeyPair();
    final ephPubKey = await ephKeyPair.extractPublicKey();
    
    print('DEBUG ENCRYPT: Ephemeral public key: ${base64UrlEncode(ephPubKey.bytes)}');

    // Perform ECDH to get shared secret
    final sharedSecret = await x25519.sharedSecretKey(
      keyPair: ephKeyPair,
      remotePublicKey: recipientPublicKey,
    );
    
    print('DEBUG ENCRYPT: Shared secret length: ${(await sharedSecret.extractBytes()).length}');

    // Derive encryption key using HKDF
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final derivedKey = await hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: ephPubKey.bytes,
      info: utf8.encode(infoLabel),
    );
    
    print('DEBUG ENCRYPT: Derived key length: ${(await derivedKey.extractBytes()).length}');

    // Encrypt the file key (FK) with derived key
    final aead = Xchacha20.poly1305Aead();
    final nonce = _generateRandomBytes(24); // XChaCha20 uses 24-byte nonce
    
    final encryptedFileKeyBox = await aead.encrypt(
      fileKey,
      secretKey: derivedKey,
      nonce: nonce,
    );

    // Create metadata
    final metadata = FileEncryptionMetadata(
      version: version,
      algorithm: 'X25519+XChaCha20-Poly1305',
      encryptedFileKey: base64UrlEncode(
        encryptedFileKeyBox.cipherText + encryptedFileKeyBox.mac.bytes,
      ),
      originalFilename: path.basename(sourceFilePath),
      mimeType: _guessMimeType(sourceFilePath),
      originalSize: await sourceFile.length(),
      ephemeralPublicKey: base64UrlEncode(ephPubKey.bytes),
      nonce: base64UrlEncode(nonce),
      sender: sender.fingerprint,
    );

    // Determine output file path
    final outputPath = _getOutputPath(sourceFilePath, outputDir);
    final outputFile = File(outputPath);

    // Encrypt file content with file key
    await _encryptFileContent(
      sourceFile: sourceFile,
      outputFile: outputFile,
      fileKey: fileKey,
      metadata: metadata,
    );

    return FileEncryptionResult(
      encryptedFilePath: outputPath,
      metadata: metadata,
    );
  }

  /// Decrypt an encrypted file
  /// Returns path to decrypted file
  Future<String> decryptFile({
    required String encryptedFilePath,
    String? outputDir,
  }) async {
    final encryptedFile = File(encryptedFilePath);
    if (!await encryptedFile.exists()) {
      throw FileSystemException('Encrypted file not found', encryptedFilePath);
    }

    // Read and parse metadata
    final metadata = await _readMetadata(encryptedFile);

    // Validate version
    if (metadata.version != version) {
      throw FormatException('Unsupported file version: ${metadata.version}');
    }

    // Load our private key
    final keyPair = await identityService.loadKeyPair();
    final ourPublicKey = await keyPair.extractPublicKey();
    
    print('DEBUG: Our public key: ${base64UrlEncode(ourPublicKey.bytes)}');
    print('DEBUG: Sender: ${metadata.sender}');

    // Parse ephemeral public key
    final ephPubKey = SimplePublicKey(
      base64Url.decode(_padBase64(metadata.ephemeralPublicKey)),
      type: KeyPairType.x25519,
    );
    
    print('DEBUG: Ephemeral public key: ${metadata.ephemeralPublicKey}');

    // Perform ECDH
    final x25519 = X25519();
    final sharedSecret = await x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: ephPubKey,
    );
    
    print('DEBUG: Shared secret extracted bytes length: ${(await sharedSecret.extractBytes()).length}');

    // Derive decryption key
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final derivedKey = await hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: ephPubKey.bytes,
      info: utf8.encode(infoLabel),
    );

    // Decrypt file key
    final encryptedFileKeyBytes = base64Url.decode(_padBase64(metadata.encryptedFileKey));
    
    // Debug logging
    print('DEBUG: Encrypted file key length: ${encryptedFileKeyBytes.length}');
    print('DEBUG: Expected: ${fileKeyLength} (key) + 16 (MAC) = ${fileKeyLength + 16}');
    
    final cipherText = encryptedFileKeyBytes.sublist(0, encryptedFileKeyBytes.length - 16);
    final macBytes = encryptedFileKeyBytes.sublist(encryptedFileKeyBytes.length - 16);
    
    print('DEBUG: Cipher text length: ${cipherText.length}');
    print('DEBUG: MAC length: ${macBytes.length}');
    
    final aead = Xchacha20.poly1305Aead();
    final nonce = base64Url.decode(_padBase64(metadata.nonce));
    
    print('DEBUG: Nonce length: ${nonce.length}');
    print('DEBUG: Derived key length: ${(await derivedKey.extractBytes()).length}');
    
    final fileKey = await aead.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
      secretKey: derivedKey,
    );

    // Determine output path
    final outputPath = _getDecryptedOutputPath(
      metadata.originalFilename,
      outputDir,
    );
    final outputFile = File(outputPath);

    // Decrypt file content
    await _decryptFileContent(
      encryptedFile: encryptedFile,
      outputFile: outputFile,
      fileKey: Uint8List.fromList(fileKey),
      metadataSize: await _getMetadataSize(encryptedFile),
    );

    return outputPath;
  }

  /// Encrypt file content with file key
  Future<void> _encryptFileContent({
    required File sourceFile,
    required File outputFile,
    required Uint8List fileKey,
    required FileEncryptionMetadata metadata,
  }) async {
    // Serialize metadata to JSON
    final metadataJson = jsonEncode(metadata.toJson());
    final metadataBytes = utf8.encode(metadataJson);
    final metadataLength = metadataBytes.length;

    // Create ChaCha20 cipher for file content
    final cipher = Chacha20.poly1305Aead();
    final fileNonce = _generateRandomBytes(12); // ChaCha20 uses 12-byte nonce
    
    // Open files for streaming
    final sink = outputFile.openWrite();
    
    try {
      // Write metadata length (4 bytes, big-endian)
      final lengthBytes = Uint8List(4);
      ByteData.view(lengthBytes.buffer).setUint32(0, metadataLength, Endian.big);
      sink.add(lengthBytes);
      
      // Write metadata
      sink.add(metadataBytes);
      
      // Write file nonce
      sink.add(fileNonce);
      
      // Read and encrypt file content in chunks
      final sourceBytes = await sourceFile.readAsBytes();
      final encryptedBox = await cipher.encrypt(
        sourceBytes,
        secretKey: SecretKey(fileKey),
        nonce: fileNonce,
      );
      
      // Write encrypted content and MAC
      sink.add(encryptedBox.cipherText);
      sink.add(encryptedBox.mac.bytes);
      
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  /// Decrypt file content with file key
  Future<void> _decryptFileContent({
    required File encryptedFile,
    required File outputFile,
    required Uint8List fileKey,
    required int metadataSize,
  }) async {
    final bytes = await encryptedFile.readAsBytes();
    
    // Calculate positions
    final metadataStart = 4;
    final nonceStart = metadataStart + metadataSize;
    final contentStart = nonceStart + 12; // 12-byte nonce for ChaCha20
    final macStart = bytes.length - 16; // 16-byte MAC
    
    // Extract components
    final fileNonce = bytes.sublist(nonceStart, contentStart);
    final cipherText = bytes.sublist(contentStart, macStart);
    final macBytes = bytes.sublist(macStart);
    
    // Decrypt
    final cipher = Chacha20.poly1305Aead();
    final plaintext = await cipher.decrypt(
      SecretBox(cipherText, nonce: fileNonce, mac: Mac(macBytes)),
      secretKey: SecretKey(fileKey),
    );
    
    // Write decrypted content
    await outputFile.writeAsBytes(plaintext);
  }

  /// Read metadata from encrypted file
  Future<FileEncryptionMetadata> _readMetadata(File file) async {
    final bytes = await file.readAsBytes();
    
    if (bytes.length < 4) {
      throw const FormatException('Invalid encrypted file: too short');
    }
    
    // Read metadata length
    final metadataLength = ByteData.view(bytes.buffer).getUint32(0, Endian.big);
    
    if (bytes.length < 4 + metadataLength) {
      throw const FormatException('Invalid encrypted file: corrupted metadata');
    }
    
    // Read and parse metadata JSON
    final metadataBytes = bytes.sublist(4, 4 + metadataLength);
    final metadataJson = utf8.decode(metadataBytes);
    final metadataMap = jsonDecode(metadataJson) as Map<String, dynamic>;
    
    return FileEncryptionMetadata.fromJson(metadataMap);
  }

  /// Get metadata size from encrypted file
  Future<int> _getMetadataSize(File file) async {
    final bytes = await file.openRead(0, 4).first;
    return ByteData.view(Uint8List.fromList(bytes).buffer).getUint32(0, Endian.big);
  }

  /// Generate a random key of specified length
  Uint8List _generateRandomKey(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  /// Generate random bytes
  List<int> _generateRandomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  /// Get output path for encrypted file
  String _getOutputPath(String sourceFilePath, String? outputDir) {
    final basename = path.basename(sourceFilePath);
    final outputName = '$basename.e2e';
    
    if (outputDir != null) {
      return path.join(outputDir, outputName);
    }
    
    final dir = path.dirname(sourceFilePath);
    return path.join(dir, outputName);
  }

  /// Get output path for decrypted file
  String _getDecryptedOutputPath(String originalFilename, String? outputDir) {
    if (outputDir != null) {
      return path.join(outputDir, originalFilename);
    }
    
    // Use temporary directory if no output specified
    final tempDir = Directory.systemTemp.path;
    return path.join(tempDir, 'decrypted_$originalFilename');
  }

  /// Guess MIME type from file extension
  String? _guessMimeType(String filePath) {
    final ext = path.extension(filePath).toLowerCase();
    final mimeTypes = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.gif': 'image/gif',
      '.pdf': 'application/pdf',
      '.txt': 'text/plain',
      '.mp4': 'video/mp4',
      '.mp3': 'audio/mpeg',
      '.zip': 'application/zip',
      '.doc': 'application/msword',
      '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    };
    return mimeTypes[ext];
  }

  /// Pad base64 string
  static String _padBase64(String s) {
    final rem = s.length % 4;
    if (rem == 0) return s;
    return s + '=' * (4 - rem);
  }
}
