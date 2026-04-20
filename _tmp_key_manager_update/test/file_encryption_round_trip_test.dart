import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:key_manager/core/crypto/identity_service.dart';
import 'package:key_manager/core/crypto/file_encryption_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  
  group('File Encryption Round Trip Tests', () {
    late IdentityService aliceIdentity;
    late IdentityService bobIdentity;
    late FileEncryptionService aliceFileService;
    late FileEncryptionService bobFileService;

    setUp(() async {
      // Create two identities for Alice and Bob
      aliceIdentity = IdentityService();
      bobIdentity = IdentityService();

      aliceFileService = FileEncryptionService(aliceIdentity);
      bobFileService = FileEncryptionService(bobIdentity);

      // Generate identities
      await aliceIdentity.generateIfMissing();
      await bobIdentity.generateIfMissing();
    });

    test('Encrypt and decrypt a text file', () async {
      // Create a test text file
      final testDir = Directory.systemTemp.createTempSync('file_test_');
      final testFile = File('${testDir.path}/test.txt');
      const originalContent = 'This is a secret message in a file!';
      await testFile.writeAsString(originalContent);

      // Get Bob's public key
      final bobPublicKey = (await bobIdentity.load())!.publicKeyB64;

      // Alice encrypts the file for Bob
      final encryptResult = await aliceFileService.encryptFile(
        sourceFilePath: testFile.path,
        recipientPublicKeyB64: bobPublicKey,
        outputDir: testDir.path,
      );

      expect(encryptResult.encryptedFilePath, endsWith('.e2e'));
      expect(File(encryptResult.encryptedFilePath).existsSync(), isTrue);
      expect(encryptResult.metadata.originalFilename, 'test.txt');
      expect(encryptResult.metadata.algorithm, 'X25519+XChaCha20-Poly1305');

      // Bob decrypts the file
      final decryptedPath = await bobFileService.decryptFile(
        encryptedFilePath: encryptResult.encryptedFilePath,
        outputDir: testDir.path,
      );

      expect(File(decryptedPath).existsSync(), isTrue);
      final decryptedContent = await File(decryptedPath).readAsString();
      expect(decryptedContent, originalContent);

      // Cleanup
      testDir.deleteSync(recursive: true);
    });

    test('Encrypt and decrypt a binary file', () async {
      // Create a test binary file with random bytes
      final testDir = Directory.systemTemp.createTempSync('file_test_');
      final testFile = File('${testDir.path}/test.bin');
      final originalBytes = List<int>.generate(1024, (i) => i % 256);
      await testFile.writeAsBytes(originalBytes);

      // Get Bob's public key
      final bobPublicKey = (await bobIdentity.load())!.publicKeyB64;

      // Alice encrypts the file for Bob
      final encryptResult = await aliceFileService.encryptFile(
        sourceFilePath: testFile.path,
        recipientPublicKeyB64: bobPublicKey,
        outputDir: testDir.path,
      );

      expect(encryptResult.encryptedFilePath, endsWith('.e2e'));
      expect(File(encryptResult.encryptedFilePath).existsSync(), isTrue);

      // Verify encrypted file is different from original
      final encryptedBytes = await File(encryptResult.encryptedFilePath).readAsBytes();
      expect(encryptedBytes, isNot(equals(originalBytes)));

      // Bob decrypts the file
      final decryptedPath = await bobFileService.decryptFile(
        encryptedFilePath: encryptResult.encryptedFilePath,
        outputDir: testDir.path,
      );

      expect(File(decryptedPath).existsSync(), isTrue);
      final decryptedBytes = await File(decryptedPath).readAsBytes();
      expect(decryptedBytes, equals(originalBytes));

      // Cleanup
      testDir.deleteSync(recursive: true);
    });

    test('Decrypt fails with wrong recipient', () async {
      // Create a test file
      final testDir = Directory.systemTemp.createTempSync('file_test_');
      final testFile = File('${testDir.path}/test.txt');
      await testFile.writeAsString('Secret message');

      // Get Bob's public key
      final bobPublicKey = (await bobIdentity.load())!.publicKeyB64;

      // Alice encrypts the file for Bob
      final encryptResult = await aliceFileService.encryptFile(
        sourceFilePath: testFile.path,
        recipientPublicKeyB64: bobPublicKey,
        outputDir: testDir.path,
      );

      // Alice tries to decrypt (should fail - encrypted for Bob)
      expect(
        () => aliceFileService.decryptFile(
          encryptedFilePath: encryptResult.encryptedFilePath,
          outputDir: testDir.path,
        ),
        throwsA(isA<Exception>()),
      );

      // Cleanup
      testDir.deleteSync(recursive: true);
    });

    test('Large file encryption and decryption', () async {
      // Create a larger test file (1MB)
      final testDir = Directory.systemTemp.createTempSync('file_test_');
      final testFile = File('${testDir.path}/large_test.bin');
      final largeData = List<int>.generate(1024 * 1024, (i) => i % 256);
      await testFile.writeAsBytes(largeData);

      // Get Bob's public key
      final bobPublicKey = (await bobIdentity.load())!.publicKeyB64;

      // Alice encrypts the file for Bob
      final encryptResult = await aliceFileService.encryptFile(
        sourceFilePath: testFile.path,
        recipientPublicKeyB64: bobPublicKey,
        outputDir: testDir.path,
      );

      expect(encryptResult.metadata.originalSize, equals(largeData.length));

      // Bob decrypts the file
      final decryptedPath = await bobFileService.decryptFile(
        encryptedFilePath: encryptResult.encryptedFilePath,
        outputDir: testDir.path,
      );

      final decryptedBytes = await File(decryptedPath).readAsBytes();
      expect(decryptedBytes.length, equals(largeData.length));
      expect(decryptedBytes, equals(largeData));

      // Cleanup
      testDir.deleteSync(recursive: true);
    });

    test('Metadata is correctly preserved', () async {
      final testDir = Directory.systemTemp.createTempSync('file_test_');
      final testFile = File('${testDir.path}/document.pdf');
      await testFile.writeAsString('PDF content');

      final bobPublicKey = (await bobIdentity.load())!.publicKeyB64;

      final encryptResult = await aliceFileService.encryptFile(
        sourceFilePath: testFile.path,
        recipientPublicKeyB64: bobPublicKey,
        outputDir: testDir.path,
      );

      expect(encryptResult.metadata.originalFilename, 'document.pdf');
      expect(encryptResult.metadata.mimeType, 'application/pdf');
      expect(encryptResult.metadata.version, 1);
      expect(encryptResult.metadata.sender, isNotEmpty);

      // Cleanup
      testDir.deleteSync(recursive: true);
    });
  });
}
