import 'package:flutter/widgets.dart';

/// What the signed-in panel reported about itself, for the About screen.
/// Held above the navigator so screens pushed over the shell can read it.
/// [version] is null until the panel answered (or when it did not).
class PanelInfoController extends ChangeNotifier {
  String? _version;
  bool _disposed = false;

  String? get version => _version;

  set version(String? value) {
    if (value == _version) return;
    _version = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class PanelInfoScope extends InheritedNotifier<PanelInfoController> {
  const PanelInfoScope({
    required PanelInfoController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// The version the panel reported, listening to changes.
  static String? versionOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PanelInfoScope>()
      ?.notifier
      ?.version;

  static PanelInfoController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<PanelInfoScope>();
    assert(scope != null, 'no PanelInfoScope above this widget');
    return scope!.notifier!;
  }
}
