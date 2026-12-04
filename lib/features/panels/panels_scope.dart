import 'package:flutter/widgets.dart';

import 'panels_controller.dart';

/// Gives the [PanelsController] to the tree and rebuilds dependants when it
/// changes.
class PanelsScope extends InheritedNotifier<PanelsController> {
  const PanelsScope({
    required PanelsController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static PanelsController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PanelsScope>();
    assert(scope != null, 'no PanelsScope above this widget');
    return scope!.notifier!;
  }

  /// The controller without listening to its changes.
  static PanelsController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<PanelsScope>();
    assert(scope != null, 'no PanelsScope above this widget');
    return scope!.notifier!;
  }
}
