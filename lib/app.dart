import 'package:flutter/material.dart';

import 'demo/demo_backend.dart';
import 'screens/sign_in_screen.dart';

class ConsenzyExampleApp extends StatelessWidget {
  const ConsenzyExampleApp({super.key, this.demoBackend});

  /// Injected by tests; the app loads the in-app demo from assets otherwise.
  final DemoBackend? demoBackend;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Consenzy example',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo, brightness: Brightness.dark),
      home: SignInScreen(demoBackend: demoBackend),
    );
  }
}
