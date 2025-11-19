import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/di/providers.dart';

class ContactsPage extends ConsumerWidget {
  const ContactsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(contactsListProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          IconButton(
            onPressed: () => context.push('/contacts/add'),
            icon: const Icon(Icons.person_add_alt_1),
            tooltip: 'Add Contact',
          ),
          IconButton(
            onPressed: () => context.push('/contacts/scan'),
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan QR',
          ),
          IconButton(
            onPressed: () => context.push('/contacts/myqr'),
            icon: const Icon(Icons.qr_code),
            tooltip: 'My QR',
          ),
        ],
      ),
      body: contacts.when(
        data: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('No contacts yet. Tap + to add.'));
          }
          return ListView.separated(
            itemBuilder: (_, i) {
              final c = list[i];
              return ListTile(
                title: Text(c.displayName),
                subtitle: Text(c.fingerprint),
                trailing: IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: c.publicKeyB64));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Public key copied')));
                  },
                ),
                onTap: () => context.pop(c),
              );
            },
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemCount: list.length,
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
