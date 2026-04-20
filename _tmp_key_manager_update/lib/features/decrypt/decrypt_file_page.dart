import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as path;
import 'package:go_router/go_router.dart';
import '../../core/di/providers.dart';

class DecryptFilePage extends ConsumerStatefulWidget {
  final String? encryptedFilePath;
  
  const DecryptFilePage({super.key, this.encryptedFilePath});

  @override
  ConsumerState<DecryptFilePage> createState() => _DecryptFilePageState();
}

class _DecryptFilePageState extends ConsumerState<DecryptFilePage> {
  String? _encryptedFilePath;
  String? _decryptedFilePath;
  String? _error;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    if (widget.encryptedFilePath != null) {
      _encryptedFilePath = widget.encryptedFilePath;
      // Auto-decrypt when file is passed
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _decryptFile();
      });
    }
  }

  Future<void> _pickEncryptedFile() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: false,
        lockParentWindow: true,
        type: FileType.custom,
        allowedExtensions: const ['e2e'],
      );

      if (picked == null || picked.files.isEmpty) {
        return;
      }

      final filePath = picked.files.single.path;
      if (filePath == null || filePath.isEmpty) {
        setState(() => _error = 'Selected file is not accessible from app storage');
        return;
      }

      setState(() {
        _encryptedFilePath = filePath;
        _decryptedFilePath = null;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Failed to pick file: $e');
    }
  }

  Future<void> _decryptFile() async {
    if (_encryptedFilePath == null) {
      setState(() => _error = 'No encrypted file selected');
      return;
    }

    setState(() {
      _isProcessing = true;
      _error = null;
      _decryptedFilePath = null;
    });

    try {
      final fileEncryptionSvc = ref.read(fileEncryptionServiceProvider);
      
      // Decrypt the file
      final decryptedPath = await fileEncryptionSvc.decryptFile(
        encryptedFilePath: _encryptedFilePath!,
      );

      setState(() {
        _decryptedFilePath = decryptedPath;
        _isProcessing = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File decrypted successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      final errorMsg = _friendlyError(e);
      setState(() {
        _error = errorMsg;
        _isProcessing = false;
      });
      
      // Show helpful dialog for MAC errors
      if (mounted && errorMsg.contains('different recipient')) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            _showWrongRecipientDialog();
          }
        });
      }
    }
  }

  void _showWrongRecipientDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Wrong Recipient'),
        content: const Text(
          'This file was encrypted for someone else.\n\n'
          'To decrypt this file, you need:\n'
          '1. The sender to encrypt it using YOUR public key\n'
          '2. Share your public key from Contacts → My QR\n\n'
          'Did you encrypt this file for yourself? Make sure you\'re using '
          'the same identity (check Identity page).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // Navigate to identity page
              context.go('/identity');
            },
            child: const Text('Check Identity'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFile() async {
    if (_decryptedFilePath == null) return;

    // On Android, we can share the file and let the user choose an app
    try {
      final file = XFile(_decryptedFilePath!);
      await Share.shareXFiles([file], subject: 'Decrypted File');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to open: $e')),
        );
      }
    }
  }

  Future<void> _saveFile() async {
    if (_decryptedFilePath == null) return;

    try {
      final selectedDir = await FilePicker.platform.getDirectoryPath(
        lockParentWindow: true,
      );

      if (!mounted || selectedDir == null || selectedDir.isEmpty) {
        return;
      }

      final source = File(_decryptedFilePath!);
      if (!await source.exists()) {
        throw Exception('Decrypted file no longer exists');
      }

      final outputName = path.basename(_decryptedFilePath!);
      final destinationPath = path.join(selectedDir, outputName);
      final destination = File(destinationPath);

      if (await destination.exists()) {
        final shouldOverwrite = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('File already exists'),
            content: Text('Replace "$outputName" in the selected folder?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );

        if (shouldOverwrite != true) {
          return;
        }
      }

      await source.copy(destinationPath);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved to: $destinationPath'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save: $e')),
        );
      }
    }
  }

  Future<void> _shareFile() async {
    if (_decryptedFilePath == null) return;

    try {
      final file = XFile(_decryptedFilePath!);
      await Share.shareXFiles([file]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to share: $e')),
        );
      }
    }
  }

  String _friendlyError(Object e) {
    final msg = e.toString();
    if (msg.contains('Encrypted file not found')) return 'File not found';
    if (msg.contains('Unsupported file version')) return 'Unsupported file format';
    if (msg.contains('Identity missing')) return 'Cannot decrypt: No identity key found';
    if (msg.contains('corrupted')) return 'File is corrupted or invalid';
    if (msg.contains('MAC') || msg.contains('SecretBox') || msg.contains('authentication')) {
      return 'Cannot decrypt: This file was encrypted for a different recipient.\n\n'
          'Make sure:\n'
          '• The sender used YOUR public key\n'
          '• You are using the same identity that was intended\n'
          '• The file wasn\'t corrupted during transfer';
    }
    return 'Decryption failed: $msg';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Decrypt File'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            // Encrypted file info
            if (_encryptedFilePath != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Encrypted File',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.lock, size: 40, color: Colors.orange),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  path.basename(_encryptedFilePath!),
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                FutureBuilder<int>(
                                  future: File(_encryptedFilePath!).length(),
                                  builder: (context, snapshot) {
                                    if (snapshot.hasData) {
                                      return Text(
                                        _formatFileSize(snapshot.data!),
                                        style: TextStyle(
                                          color: Colors.grey[600],
                                          fontSize: 12,
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Pick encrypted file from inside app
            if (_decryptedFilePath == null && !_isProcessing) ...[
              OutlinedButton.icon(
                onPressed: _pickEncryptedFile,
                icon: const Icon(Icons.folder_open),
                label: Text(_encryptedFilePath == null ? 'Select .e2e File' : 'Change File'),
              ),
              const SizedBox(height: 12),
            ],

            // Decrypt button
            if (_decryptedFilePath == null && !_isProcessing) ...[
              ElevatedButton.icon(
                onPressed: _encryptedFilePath != null ? _decryptFile : null,
                icon: const Icon(Icons.lock_open),
                label: const Text('Decrypt File'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ],

            // Processing indicator
            if (_isProcessing) ...[
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Decrypting file...'),
                    ],
                  ),
                ),
              ),
            ],

            // Error display
            if (_error != null) ...[
              const SizedBox(height: 16),
              Card(
                color: Colors.red[50],
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _decryptFile,
                child: const Text('Try Again'),
              ),
            ],

            // Success with actions
            if (_decryptedFilePath != null) ...[
              const SizedBox(height: 16),
              Card(
                color: Colors.green[50],
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.check_circle, color: Colors.green[700]),
                          const SizedBox(width: 8),
                          const Text(
                            'File Decrypted Successfully',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.insert_drive_file, size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  path.basename(_decryptedFilePath!),
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                FutureBuilder<int>(
                                  future: File(_decryptedFilePath!).length(),
                                  builder: (context, snapshot) {
                                    if (snapshot.hasData) {
                                      return Text(
                                        _formatFileSize(snapshot.data!),
                                        style: TextStyle(
                                          color: Colors.grey[600],
                                          fontSize: 12,
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 8),
                      const Text(
                        'What would you like to do?',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _openFile,
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Open'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: _shareFile,
                            icon: const Icon(Icons.share),
                            label: const Text('Share'),
                          ),
                          ElevatedButton.icon(
                            onPressed: _saveFile,
                            icon: const Icon(Icons.save),
                            label: const Text('Save'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // Help text
            if (_encryptedFilePath == null && !_isProcessing) ...[
              const SizedBox(height: 24),
              Card(
                color: Colors.blue[50],
                child: const Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.blue),
                          SizedBox(width: 8),
                          Text(
                            'How to decrypt files',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        '1. Tap on any .e2e file you receive\n'
                        '2. Select "Key Manager" to open it, or browse from this screen\n'
                        '3. Tap Decrypt File',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}
