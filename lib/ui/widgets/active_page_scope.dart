import 'package:flutter/widgets.dart';

/// Tells a page kept alive inside an [IndexedStack] whether it is the page
/// currently shown, so desktop pages can move keyboard focus when they open
/// or close (for example, focusing the Sale search for a USB barcode scanner).
class ActivePageScope extends InheritedWidget {
  const ActivePageScope({
    super.key,
    required this.active,
    required super.child,
  });

  final bool active;

  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<ActivePageScope>()
            ?.active ??
        true;
  }

  @override
  bool updateShouldNotify(ActivePageScope oldWidget) =>
      active != oldWidget.active;
}
