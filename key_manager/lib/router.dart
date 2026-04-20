import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'features/home/home_page.dart';
import 'features/identity/identity_page.dart';
import 'features/encrypt/encrypt_page.dart';
import 'features/encrypt/encrypt_file_page.dart';
import 'features/decrypt/decrypt_page.dart';
import 'features/decrypt/decrypt_file_page.dart';
import 'features/settings/settings_page.dart';
import 'features/contacts/contacts_page.dart';
import 'features/contacts/add_contact_page.dart';
import 'features/contacts/scan_qr_page.dart';
import 'features/contacts/my_key_qr_page.dart';

final appRouter = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomePage(),
      routes: [
        GoRoute(
          path: 'identity',
          builder: (context, state) => const IdentityPage(),
        ),
        GoRoute(
          path: 'encrypt',
          builder: (context, state) => const EncryptPage(),
        ),
        GoRoute(
          path: 'encrypt-file',
          builder: (context, state) {
            final extra = state.extra;
            String? filePath;
            bool autoEncrypt = false;
            bool autoPickFile = false;
            
            if (extra is String) {
              // Direct file path (from home page navigation)
              filePath = extra;
            } else if (extra is Map<String, dynamic>) {
              // From share intent with auto-encrypt flag
              filePath = extra['path'] as String?;
              autoEncrypt = extra['autoEncrypt'] as bool? ?? false;
              autoPickFile = extra['autoPickFile'] as bool? ?? false;
            } else {
              // Fallback to query parameter
              filePath = state.uri.queryParameters['file'];
            }
            
            return EncryptFilePage(
              sharedFilePath: filePath,
              autoEncrypt: autoEncrypt,
              autoPickFile: autoPickFile,
            );
          },
        ),
        GoRoute(
          path: 'decrypt',
          builder: (context, state) => const DecryptPage(),
        ),
        GoRoute(
          path: 'decrypt-file',
          builder: (context, state) {
            final extra = state.extra;
            String? filePath;
            
            if (extra is String) {
              filePath = extra;
            } else {
              filePath = state.uri.queryParameters['file'];
            }
            
            return DecryptFilePage(encryptedFilePath: filePath);
          },
        ),
        GoRoute(
          path: 'settings',
          builder: (context, state) => const SettingsPage(),
        ),
        GoRoute(
          path: 'contacts',
          builder: (context, state) => const ContactsPage(),
          routes: [
            GoRoute(
              path: 'add',
              builder: (context, state) => const AddContactPage(),
            ),
            GoRoute(
              path: 'scan',
              builder: (context, state) => const ScanQrPage(),
            ),
            GoRoute(
              path: 'myqr',
              builder: (context, state) => const MyKeyQrPage(),
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('Not found')),
    body: Center(child: Text(state.error?.toString() ?? 'Unknown route')),
  ),
);
