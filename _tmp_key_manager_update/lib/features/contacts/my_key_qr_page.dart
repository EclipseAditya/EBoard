import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/di/providers.dart';

class MyKeyQrPage extends ConsumerWidget {
  const MyKeyQrPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idAsync = ref.watch(identityFutureProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My Key QR')),
      body: Center(
        child: idAsync.when(
          data: (id) {
            if (id == null) {
              return const Text('No identity yet. Open Identity to generate.');
            }
            final payload = jsonEncode({'name': 'User', 'pub': id.publicKeyB64});
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                QrImageView(
                  data: payload,
                  version: QrVersions.auto,
                  size: 260.0,
                ),
                const SizedBox(height: 16),
                SelectableText(id.publicKeyB64, textAlign: TextAlign.center),
              ],
            );
          },
          loading: () => const CircularProgressIndicator(),
          error: (e, _) => Text('Error: $e'),
        ),
      ),
    );
  }
}
