import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Key Manager')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/identity'),
              icon: const Icon(Icons.fingerprint),
              label: const Text('Identity'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/encrypt'),
              icon: const Icon(Icons.lock_outline),
              label: const Text('Encrypt Text'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/encrypt-file'),
              icon: const Icon(Icons.attach_file),
              label: const Text('Encrypt File'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/decrypt'),
              icon: const Icon(Icons.lock_open),
              label: const Text('Decrypt Text'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/decrypt-file'),
              icon: const Icon(Icons.folder_open),
              label: const Text('Decrypt File'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/contacts'),
              icon: const Icon(Icons.contacts),
              label: const Text('Contacts'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => context.go('/settings'),
              icon: const Icon(Icons.settings),
              label: const Text('Settings'),
            ),
            const Spacer(),
            const Text('MVP features in progress', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
