import 'dart:convert';
import 'dart:io';

import 'package:consenzy_example/demo/demo_backend.dart';
import 'package:consenzy_example/demo/demo_store.dart';

/// The same synthetic fixtures the app bundles (assets/demo-fixtures.json).
Map<String, Object?> loadFixtures() =>
    (jsonDecode(File('assets/demo-fixtures.json').readAsStringSync()) as Map).cast<String, Object?>();

DemoStore newStore({DateTime Function()? clock}) => DemoStore(loadFixtures(), clock: clock);

/// The in-app demo backend with no artificial latency.
DemoBackend newDemoBackend({DateTime Function()? clock}) => DemoBackend(newStore(clock: clock));

const adult = 'CUST-DEMO-0001';
const minor = 'CUST-DEMO-CHILD-7';
