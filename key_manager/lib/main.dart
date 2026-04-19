import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'router.dart';
import 'core/platform/keyboard_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: KeyManagerApp()));
}

class KeyManagerApp extends ConsumerStatefulWidget {
  const KeyManagerApp({super.key});

  @override
  ConsumerState<KeyManagerApp> createState() => _KeyManagerAppState();
}

class _KeyManagerAppState extends ConsumerState<KeyManagerApp> {
  @override
  void initState() {
    super.initState();
    // Setup keyboard bridge handlers
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(keyboardBridgeProvider).setupHandlers();
      _setupSharingIntentListener();
    });
  }

  void _setupSharingIntentListener() {
    // Listen for files shared to the app while running
    ReceiveSharingIntent.instance.getMediaStream().listen((List<SharedMediaFile> files) {
      if (files.isNotEmpty && mounted) {
        final filePath = files.first.path;
        debugPrint('Received shared file: $filePath');
        
        // Small delay to ensure router is ready
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            // Check if it's an encrypted file (.e2e) -> decrypt
            if (filePath.endsWith('.e2e')) {
              appRouter.go('/decrypt-file', extra: filePath);
            } else {
              // Regular file -> encrypt with auto-encrypt mode
              appRouter.go('/encrypt-file', extra: {'path': filePath, 'autoEncrypt': true});
            }
          }
        });
      }
    }, onError: (err) {
      debugPrint('Error receiving shared file: $err');
    });

    // Check for files shared while app was closed
    ReceiveSharingIntent.instance.getInitialMedia().then((List<SharedMediaFile> files) {
      if (files.isNotEmpty && mounted) {
        final filePath = files.first.path;
        debugPrint('Initial shared file: $filePath');
        
        // Delay to ensure app and router are fully initialized
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            if (filePath.endsWith('.e2e')) {
              appRouter.go('/decrypt-file', extra: filePath);
            } else {
              // Regular file -> encrypt with auto-encrypt mode
              appRouter.go('/encrypt-file', extra: {'path': filePath, 'autoEncrypt': true});
            }
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      useMaterial3: true,
    );

    return MaterialApp.router(
      title: 'Key Manager v1.1 🔐',
      theme: theme,
      routerConfig: appRouter,
    );
  }
}
