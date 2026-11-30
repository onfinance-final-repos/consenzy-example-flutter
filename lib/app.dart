// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_state.dart';
import 'demo/demo_backend.dart';
import 'screens/sign_in_screen.dart';
import 'theme/brand.dart';

class ConsenzyExampleApp extends StatefulWidget {
  const ConsenzyExampleApp({super.key, this.demoBackend, this.initialMode});

  /// Injected by tests; the app loads the in-app demo from assets otherwise.
  final DemoBackend? demoBackend;

  /// Overrides the default mode (tests).
  final ExampleMode? initialMode;

  @override
  State<ConsenzyExampleApp> createState() => _ConsenzyExampleAppState();
}

class _ConsenzyExampleAppState extends State<ConsenzyExampleApp> {
  late final AppState _state = AppState(demoBackend: widget.demoBackend, mode: widget.initialMode);

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      // The theme follows the organisation the sign-in screen loaded (GET /organization).
      child: ListenableBuilder(
        listenable: _state,
        builder: (context, _) => MaterialApp(
          title: _state.organization.name,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brand.of(_state.organization.reType)),
          home: const SignInScreen(),
        ),
      ),
    );
  }
}
