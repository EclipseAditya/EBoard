import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/providers.dart';
import '../../core/data/backup_service.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: () async {
                final pass = await _promptText(context, 'Enter passphrase for backup');
                if (pass == null || pass.isEmpty) return;
                final backup = await BackupService(ref.read(identityServiceProvider), ref.read(contactsStoreProvider)).export(pass);
                await showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Backup Data'),
                    content: SingleChildScrollView(child: SelectableText(backup)),
                    actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
                  ),
                );
              },
              icon: const Icon(Icons.backup_outlined),
              label: const Text('Export Backup'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () async {
                final pass = await _promptText(context, 'Enter passphrase to import');
                if (pass == null || pass.isEmpty) return;
                final data = await _promptMultiline(context, 'Paste backup blob');
                if (data == null || data.isEmpty) return;
                final ok = await BackupService(ref.read(identityServiceProvider), ref.read(contactsStoreProvider)).import(pass, data);
                if (ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Import complete')));
                  ref.invalidate(identityFutureProvider);
                  ref.invalidate(contactsListProvider);
                }
              },
              icon: const Icon(Icons.restore_page_outlined),
              label: const Text('Import Backup'),
            ),
            const Spacer(),
            const Text('Security tips and hardening to follow', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

Future<String?> _promptText(BuildContext context, String title) async {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, obscureText: true),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.of(context).pop(ctrl.text), child: const Text('OK')),
      ],
    ),
  );
}

Future<String?> _promptMultiline(BuildContext context, String title) async {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, minLines: 3, maxLines: 8),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.of(context).pop(ctrl.text), child: const Text('OK')),
      ],
    ),
  );
}
