import 'package:flutter/foundation.dart';

/// Global change signal. Any screen or service that mutates data calls
/// [refreshAll]; every page listens to this notifier and reloads, which is the
/// Flutter equivalent of `MainActivity.updateAllFragments()`.
class AppState extends ChangeNotifier {
  int _revision = 0;

  int get revision => _revision;

  void refreshAll() {
    _revision++;
    notifyListeners();
  }
}
