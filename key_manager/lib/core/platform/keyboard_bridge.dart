import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../crypto/envelope_service.dart';
import '../crypto/file_encryption_service.dart';
import '../data/contacts_store.dart';
import '../di/providers.dart';

/// Method channel bridge for the native keyboard to access Flutter crypto operations
class KeyboardBridge {
  static const MethodChannel _channel = MethodChannel('com.example.key_manager/keyboard');
  
  final EnvelopeService _envelopeService;
  final FileEncryptionService _fileEncryptionService;
  final ContactsStore _contactsStore;
  
  KeyboardBridge(
    this._envelopeService,
    this._fileEncryptionService,
    this._contactsStore,
  );
  
  void setupHandlers() {
    _channel.setMethodCallHandler(_handleMethod);
  }
  
  Future<dynamic> _handleMethod(MethodCall call) async {
    try {
      switch (call.method) {
        case 'encrypt':
          return await _handleEncrypt(call.arguments);
        case 'decrypt':
          return await _handleDecrypt(call.arguments);
        case 'encryptFile':
          return await _handleEncryptFile(call.arguments);
        case 'listContacts':
          return await _handleListContacts();
        default:
          throw PlatformException(
            code: 'UNIMPLEMENTED',
            message: 'Method ${call.method} not implemented',
          );
      }
    } catch (e) {
      throw PlatformException(
        code: 'ERROR',
        message: e.toString(),
      );
    }
  }
  
  Future<Map<String, dynamic>> _handleEncrypt(dynamic args) async {
    final map = args as Map;
    final plaintext = map['plaintext'] as String;
    final recipientKey = map['recipientKey'] as String;
    
    try {
      final result = await _envelopeService.encryptText(
        plaintext: plaintext,
        recipientPublicKeyB64: recipientKey,
      );
      return {'success': true, 'encrypted': result.envelope};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }
  
  Future<Map<String, dynamic>> _handleDecrypt(dynamic args) async {
    final map = args as Map;
    final encrypted = (map['encrypted'] ?? map['envelope']) as String;
    
    try {
      final plaintext = await _envelopeService.decryptText(envelope: encrypted);
      return {'success': true, 'plaintext': plaintext};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }
  
  Future<List<Map<String, dynamic>>> _handleListContacts() async {
    final contacts = await _contactsStore.list();
    return contacts.map((c) => {
      'name': c.displayName,
      'publicKey': c.publicKeyB64,
      'fingerprint': c.fingerprint,
    }).toList();
  }
  
  /// Handle file encryption request from keyboard
  /// Arguments: {sourceFilePath: String, recipientKey: String}
  /// Returns: {success: bool, encryptedFilePath?: String, error?: String}
  Future<Map<String, dynamic>> _handleEncryptFile(dynamic args) async {
    final map = args as Map;
    final sourceFilePath = map['sourceFilePath'] as String;
    final recipientKey = map['recipientKey'] as String;
    
    try {
      final result = await _fileEncryptionService.encryptFile(
        sourceFilePath: sourceFilePath,
        recipientPublicKeyB64: recipientKey,
      );
      return {
        'success': true,
        'encryptedFilePath': result.encryptedFilePath,
      };
    } catch (e) {
      return {
        'success': false,
        'error': e.toString(),
      };
    }
  }
}

/// Provider for keyboard bridge
final keyboardBridgeProvider = Provider<KeyboardBridge>((ref) {
  final envelope = ref.read(envelopeServiceProvider);
  final fileEncryption = ref.read(fileEncryptionServiceProvider);
  final contacts = ref.read(contactsStoreProvider);
  return KeyboardBridge(envelope, fileEncryption, contacts);
});
