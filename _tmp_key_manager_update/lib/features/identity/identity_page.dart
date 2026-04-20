import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/providers.dart';

class IdentityPage extends ConsumerWidget {
  const IdentityPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncIdentity = ref.watch(identityFutureProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Identity')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: asyncIdentity.when(
          data: (id) {
            if (id == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'No identity found.',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () async {
                      await generateIdentity(ref);
                    },
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Generate Identity'),
                  ),
                ],
              );
            }
            return ListView(
              children: [
                ListTile(
                  title: const Text('Fingerprint'),
                  subtitle: Text(id.fingerprint),
                ),
                const Divider(),
                ListTile(
                  title: const Text('Public Key (base64url)'),
                  subtitle: Text(
                    id.publicKeyB64,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Copy Public Key',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: id.publicKeyB64));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Public key copied to clipboard'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  title: const Text('Created At'),
                  subtitle: Text(id.createdAt.toIso8601String()),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    // Just reload from secure storage
                    ref.invalidate(identityFutureProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, st) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Error: $e'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => ref.invalidate(identityFutureProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
