import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as path;
import '../../core/di/providers.dart';
import '../../core/data/contacts_store.dart';
import '../contacts/contacts_page.dart';

class EncryptFilePage extends ConsumerStatefulWidget {
  final String? sharedFilePath;
  final bool autoEncrypt; // Auto-encrypt and share after recipient selection
  final bool autoPickFile; // Auto-open file picker on page launch
  
  const EncryptFilePage({
    super.key,
    this.sharedFilePath,
    this.autoEncrypt = false,
    this.autoPickFile = false,
  });

  @override
  ConsumerState<EncryptFilePage> createState() => _EncryptFilePageState();
}

class _EncryptFilePageState extends ConsumerState<EncryptFilePage> {
  final _recipientCtrl = TextEditingController();
  String? _selectedFilePath;
  String? _encryptedFilePath;
  String? _error;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    if (widget.sharedFilePath != null) {
      _selectedFilePath = widget.sharedFilePath;
    }

    if (widget.autoPickFile && widget.sharedFilePath == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pickFile();
      });
    }

    // If launched in auto-encrypt mode, immediately show contacts picker
    if (widget.autoEncrypt) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // If a recipient is already provided, start encrypting immediately
        if (_recipientCtrl.text.trim().isNotEmpty) {
          await _autoEncryptAndShare();
          return;
        }

        // Otherwise, present the contacts page so the user can pick a recipient
        final contact = await Navigator.of(context).push<Contact>(
          MaterialPageRoute(builder: (_) => const ContactsPage()),
        );

        if (!mounted) return;
        if (contact != null) {
          setState(() => _recipientCtrl.text = contact.publicKeyB64);
          // Trigger auto encrypt + share once a contact is selected
          await _autoEncryptAndShare();
        }
      });
    }
  }

  @override
  void dispose() {
    _recipientCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: false,
        lockParentWindow: true,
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
        _selectedFilePath = filePath;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Failed to pick file: $e');
    }
  }

  Future<void> _encryptFile() async {
    if (_selectedFilePath == null) {
      setState(() => _error = 'Please select a file first');
      return;
    }

    if (_recipientCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Please select a recipient');
      return;
    }

    setState(() {
      _isProcessing = true;
      _error = null;
      _encryptedFilePath = null;
    });

    try {
      final fileEncryptionSvc = ref.read(fileEncryptionServiceProvider);
      final result = await fileEncryptionSvc.encryptFile(
        sourceFilePath: _selectedFilePath!,
        recipientPublicKeyB64: _recipientCtrl.text.trim(),
      );

      setState(() {
        _encryptedFilePath = result.encryptedFilePath;
        _isProcessing = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File encrypted successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _error = _friendlyError(e);
        _isProcessing = false;
      });
    }
  }

  Future<void> _autoEncryptAndShare() async {
    if (_selectedFilePath == null || _recipientCtrl.text.trim().isEmpty) return;
    
    setState(() => _isProcessing = true);
    
    try {
      final fileEncryptionSvc = ref.read(fileEncryptionServiceProvider);
      final result = await fileEncryptionSvc.encryptFile(
        sourceFilePath: _selectedFilePath!,
        recipientPublicKeyB64: _recipientCtrl.text.trim(),
      );

      if (mounted) {
        // Auto-share immediately
        await Share.shareXFiles(
          [XFile(result.encryptedFilePath)],
          subject: 'Encrypted File',
          text: 'This file is encrypted with E2E Key Manager',
        );
        
        // Navigate back after sharing
        if (mounted) {
          context.go('/');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Encryption failed: ${_friendlyError(e)}')),
        );
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _shareEncryptedFile() async {
    if (_encryptedFilePath == null) return;

    try {
      final file = XFile(_encryptedFilePath!);
      await Share.shareXFiles(
        [file],
        subject: 'Encrypted File',
        text: 'This file is encrypted with E2E Key Manager',
      );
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
    if (msg.contains('Source file not found')) return 'File not found';
    if (msg.contains('E-RECIPIENT')) return 'Invalid recipient key';
    return msg;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.autoEncrypt ? 'Select Recipient' : 'Encrypt File'),
      ),
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: ListView(
              children: [
                // File selection
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Selected File',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_selectedFilePath != null) ...[
                          Row(
                            children: [
                              const Icon(Icons.insert_drive_file, size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      path.basename(_selectedFilePath!),
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    FutureBuilder<int>(
                                      future: File(_selectedFilePath!).length(),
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
                        ] else ...[
                          const Text(
                            'No file selected',
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton.icon(
                            onPressed: _pickFile,
                            icon: const Icon(Icons.folder_open),
                            label: const Text('Select File'),
                          ),
                        ],
                        if (_selectedFilePath != null) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _pickFile,
                            icon: const Icon(Icons.edit),
                            label: const Text('Change File'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Recipient selection
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _recipientCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Recipient Public Key',
                          border: OutlineInputBorder(),
                          helperText: 'Select from contacts or paste key',
                        ),
                        maxLines: 2,
                        onSubmitted: widget.autoEncrypt ? (_) => _autoEncryptAndShare() : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Pick from contacts',
                      onPressed: () async {
                        final contact = await Navigator.of(context).push<Contact>(
                          MaterialPageRoute(
                            builder: (_) => const ContactsPage(),
                          ),
                        );
                        if (mounted && contact != null) {
                          setState(() => _recipientCtrl.text = contact.publicKeyB64);
                          
                          // Auto-trigger encryption in auto-encrypt mode
                          if (widget.autoEncrypt) {
                            _autoEncryptAndShare();
                          }
                        }
                      },
                      icon: const Icon(Icons.contacts),
                      iconSize: 32,
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Encrypt button (hidden in auto-encrypt mode)
                if (!widget.autoEncrypt)
                  ElevatedButton.icon(
                    onPressed: _isProcessing ? null : _encryptFile,
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.lock),
                    label: Text(_isProcessing ? 'Encrypting...' : 'Encrypt File'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),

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
                ],

                if (_encryptedFilePath != null && !widget.autoEncrypt) ...[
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
                                'File Encrypted Successfully',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Output: ${_encryptedFilePath!.split('/').last}',
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _shareEncryptedFile,
                              icon: const Icon(Icons.share),
                              label: const Text('Share Encrypted File'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Loading overlay during auto-encrypt
          if (_isProcessing && widget.autoEncrypt)
            Container(
              color: Colors.black54,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'Encrypting file...',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
        ],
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
