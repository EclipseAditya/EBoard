import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/di/providers.dart';
import '../../core/data/contacts_store.dart';

class ScanQrPage extends ConsumerStatefulWidget {
  const ScanQrPage({super.key});

  @override
  ConsumerState<ScanQrPage> createState() => _ScanQrPageState();
}

class _ScanQrPageState extends ConsumerState<ScanQrPage> {
  bool _handled = false;
  String? _error;

  Future<void> _handle(String raw) async {
    if (_handled) return;
    _handled = true;
    try {
      String? name;
      String pub;
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        pub = m['pub'] as String;
        name = (m['name'] as String?)?.trim();
      } catch (_) {
        pub = raw.trim();
      }
      final fp = await ContactsStore.computeFingerprint(pub);
      final contact = Contact(
        displayName: name?.isNotEmpty == true ? name! : fp,
        publicKeyB64: pub,
        fingerprint: fp,
        addedAt: DateTime.now().toUtc(),
      );
      await saveContact(ref, contact);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() {
        _handled = false;
        _error = 'Invalid QR: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              final barcode = capture.barcodes.firstOrNull;
              if (barcode?.rawValue != null) {
                _handle(barcode!.rawValue!);
              }
            },
          ),
          if (_error != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                color: Colors.black87,
                padding: const EdgeInsets.all(12),
                child: Text(_error!, style: const TextStyle(color: Colors.white)),
              ),
            ),
        ],
      ),
    );
  }
}
