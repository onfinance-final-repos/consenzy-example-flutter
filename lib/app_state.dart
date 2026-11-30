// App-wide state that outlives a sign-in: where sessions come from (in-app demo or session server) and which
// organisation the app is branded as. Screens read it through AppScope; the theme follows the organisation.

import 'package:flutter/widgets.dart';

import 'demo/demo_backend.dart';
import 'session/backend.dart';
import 'session/session_server_backend.dart';

enum ExampleMode { inAppDemo, sessionServer }

class AppState extends ChangeNotifier {
  AppState({this.demoBackend, ExampleMode? mode, String? serverUrl})
      : mode = mode ?? (sessionServerUrlFromBuild ? ExampleMode.sessionServer : ExampleMode.inAppDemo),
        serverUrl = serverUrl ?? defaultSessionServerUrl();

  /// Injected by tests; the app loads the in-app demo from assets otherwise.
  final DemoBackend? demoBackend;

  /// Default: Session server when the build named one (`--dart-define=SESSION_SERVER_URL`), else the in-app demo.
  ExampleMode mode;
  String serverUrl;

  Organization _organization = Organization.fallback;

  Organization get organization => _organization;

  set organization(Organization value) {
    if (value == _organization) return;
    _organization = value;
    notifyListeners();
  }

  // The in-app demo keeps its in-memory data for the life of the app, across log-outs.
  DemoBackend? _sharedDemo;

  Future<ExampleBackend> backend() async => switch (mode) {
        ExampleMode.inAppDemo => demoBackend ?? (_sharedDemo ??= await DemoBackend.load()),
        ExampleMode.sessionServer => SessionServerBackend(serverUrl.trim()),
      };
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  /// The app state; the caller rebuilds when the organisation changes.
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// The app state without subscribing (event handlers, initState).
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
