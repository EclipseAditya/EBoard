import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/providers.dart';

class DecryptPage extends ConsumerStatefulWidget {
  const DecryptPage({super.key});

  @override
  ConsumerState<DecryptPage> createState() => _DecryptPageState();
}

class _DecryptPageState extends ConsumerState<DecryptPage> {
  final _envelopeCtrl = TextEditingController();
  String? _plaintext;
  String? _error;

  @override
  void dispose() {
    _envelopeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final envelopeSvc = ref.read(envelopeServiceProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Decrypt')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            TextField(
              controller: _envelopeCtrl,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Envelope (base64url JSON)',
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
                  final pt = await envelopeSvc.decryptText(envelope: _envelopeCtrl.text.trim());
                  setState(() {
                    _plaintext = pt;
                  });
                } catch (e) {
                  setState(() {
                    _error = e.toString();
                  });
                }
              },
              icon: const Icon(Icons.lock_open),
              label: const Text('Decrypt'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            if (_plaintext != null) ...[
              const SizedBox(height: 16),
              const Text('Plaintext:'),
              const SizedBox(height: 4),
              SelectableText(_plaintext!, style: const TextStyle(fontFamily: 'monospace')),
            ],
          ],
        ),
      ),
    );
  }
}
