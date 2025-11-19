import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'router.dart';
import 'core/platform/keyboard_bridge.dart';
import 'core/di/providers.dart';

void main() {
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      useMaterial3: true,
    );

    return MaterialApp.router(
      title: 'Key Manager',
      theme: theme,
      routerConfig: appRouter,
    );
  }
}
