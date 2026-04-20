import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/providers.dart';
import '../contacts/contacts_page.dart';
import '../../core/data/contacts_store.dart';

class EncryptPage extends ConsumerStatefulWidget {
  const EncryptPage({super.key});

  @override
  ConsumerState<EncryptPage> createState() => _EncryptPageState();
}

class _EncryptPageState extends ConsumerState<EncryptPage> {
  final _recipientCtrl = TextEditingController();
  final _plainCtrl = TextEditingController();
  String? _output;
  String? _alg;
  String? _error;

  @override
  void dispose() {
    _recipientCtrl.dispose();
    _plainCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final envelopeSvc = ref.read(envelopeServiceProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Encrypt')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _recipientCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Recipient Public Key (base64url)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Pick from contacts',
                  onPressed: () async {
                    final res = await Navigator.of(context).push<Contact>(
                      MaterialPageRoute(builder: (_) => const ContactsPage()),
                    );
                    if (mounted && res != null) {
                      setState(() => _recipientCtrl.text = res.publicKeyB64);
                    }
                  },
                  icon: const Icon(Icons.contacts),
                )
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _plainCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Plaintext',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () async {
                setState(() {
                  _error = null;
                });
                try {
                  final res = await envelopeSvc.encryptText(
                    recipientPublicKeyB64: _recipientCtrl.text.trim(),
                    plaintext: _plainCtrl.text,
                  );
                  setState(() {
                    _output = res.envelope;
                    _alg = res.algorithm;
                  });
                } catch (e) {
                  setState(() {
                    _error = _friendly(e);
                  });
                }
              },
              icon: const Icon(Icons.lock_outline),
              label: const Text('Encrypt'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            if (_output != null) ...[
              const SizedBox(height: 16),
              Text('Algorithm: ${_alg ?? ''}'),
              const SizedBox(height: 8),
              SelectableText(_output!, style: const TextStyle(fontFamily: 'monospace')),
            ],
          ],
        ),
      ),
    );
  }
}

String _friendly(Object e) {
  final msg = e.toString();
  if (msg.contains('E-RECIPIENT-EMPTY')) return 'Recipient key required';
  if (msg.contains('E-RECIPIENT-NOT-BASE64URL')) return 'Recipient key is not valid base64url';
  if (msg.contains('E-RECIPIENT-LEN-')) return 'Recipient key must be 32 raw bytes (X25519)';
  if (msg.contains('E-PLAINTEXT-EMPTY')) return 'Plaintext cannot be empty';
  return msg;
}
