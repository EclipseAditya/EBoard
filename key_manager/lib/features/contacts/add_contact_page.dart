import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/providers.dart';
import '../../core/data/contacts_store.dart';

class AddContactPage extends ConsumerStatefulWidget {
  const AddContactPage({super.key});

  @override
  ConsumerState<AddContactPage> createState() => _AddContactPageState();
}

class _AddContactPageState extends ConsumerState<AddContactPage> {
  final _nameCtrl = TextEditingController();
  final _pubCtrl = TextEditingController();
  String? _fingerprint;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pubCtrl.dispose();
    super.dispose();
  }

  Future<void> _computeFingerprint() async {
    setState(() => _error = null);
    try {
      final fp = await ContactsStore.computeFingerprint(_pubCtrl.text.trim());
      setState(() => _fingerprint = fp);
    } catch (e) {
      setState(() {
        _fingerprint = null;
        _error = 'Invalid public key: $e';
      });
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final pub = _pubCtrl.text.trim();
    if (name.isEmpty || pub.isEmpty) {
      setState(() => _error = 'Name and public key required');
      return;
    }
    try {
      final fp = await ContactsStore.computeFingerprint(pub);
      final contact = Contact(
        displayName: name,
        publicKeyB64: pub,
        fingerprint: fp,
        addedAt: DateTime.now().toUtc(),
      );
      await saveContact(ref, contact);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = 'Failed to save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Contact')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Display Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pubCtrl,
              decoration: const InputDecoration(labelText: 'Public Key (base64url)'),
              onChanged: (_) => _computeFingerprint(),
            ),
            const SizedBox(height: 12),
            if (_fingerprint != null) Text('Fingerprint: $_fingerprint'),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Save Contact'),
            )
          ],
        ),
      ),
    );
  }
}
