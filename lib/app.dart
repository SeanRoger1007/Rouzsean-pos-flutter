import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_state.dart';
import 'domain/theme_controller.dart';
import 'ui/splash_page.dart';
import 'ui/theme.dart';

/// Root widget: wires the global [AppState] and the light/dark [ThemeController].
class RouzseanApp extends StatelessWidget {
  const RouzseanApp({super.key, required this.appState, this.initError});

  final AppState appState;
  final Object? initError;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: appState),
        ChangeNotifierProvider<ThemeController>(
          create: (_) => ThemeController(),
        ),
      ],
      child: Consumer<ThemeController>(
        builder: (context, themeController, _) => MaterialApp(
          title: 'Rouzsean POS System',
          debugShowCheckedModeBanner: false,
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: themeController.isDark ? ThemeMode.dark : ThemeMode.light,
          home: initError != null
              ? _StartupErrorPage(error: initError!)
              : const SplashPage(),
        ),
      ),
    );
  }
}

class _StartupErrorPage extends StatelessWidget {
  const _StartupErrorPage({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 64,
                color: AppColors.materialRed,
              ),
              const SizedBox(height: 16),
              const Text(
                'The database could not be opened.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('$error', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
