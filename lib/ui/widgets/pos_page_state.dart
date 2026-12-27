import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';

/// Base state for pages that show database-backed data.
///
/// It mirrors the original `UpdatableFragment` + `MainActivity.updateAllFragments()`
/// pattern: the page listens to [AppState] and reloads whenever any part of the
/// app calls `AppState.refreshAll()`. A load-generation token discards results
/// of superseded async loads.
mixin PosPageState<T extends StatefulWidget> on State<T> {
  AppState? _appState;
  int _loadGeneration = 0;

  AppState get app => _appState!;

  @override
  void initState() {
    super.initState();
    _appState = context.read<AppState>();
    _appState!.addListener(_handleAppStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reload();
    });
  }

  void _handleAppStateChanged() {
    if (mounted) reload();
  }

  @override
  void dispose() {
    _appState?.removeListener(_handleAppStateChanged);
    super.dispose();
  }

  /// Starts a new load and returns its token; pass to [isCurrent] after awaits.
  int beginLoad() => ++_loadGeneration;

  bool isCurrent(int token) => mounted && token == _loadGeneration;

  /// Reloads the page's data. Implementations should call `setState` only when
  /// [isCurrent] is true.
  Future<void> reload();
}
