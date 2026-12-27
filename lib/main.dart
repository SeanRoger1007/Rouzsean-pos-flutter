import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_state.dart';
import 'core/bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appState = AppState();
  Object? initError;
  try {
    await AppBootstrap.init(appState);
  } catch (e, st) {
    initError = e;
    debugPrint('App start failed: $e\n$st');
  }
  runApp(RouzseanApp(appState: appState, initError: initError));
}
