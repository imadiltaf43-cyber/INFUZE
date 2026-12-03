import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/theme.dart';
import 'features/home/session_gate.dart';

// Automatic retries are off: a failed request shows an error with a Retry button
// instead of an endless loading spinner (Riverpod 3 retries failed providers by default).
void main() =>
    runApp(ProviderScope(retry: (_, _) => null, child: const MyApp()));

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'INFUZE',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: const SessionGate(),
  );
}
