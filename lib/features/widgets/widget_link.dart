import 'package:flutter/widgets.dart';

/// Where a tap on a widget leads (FR-032): one server, or the server list of
/// a panel. The native views build the address; `parse` reads it:
///
/// * `gameplane://widget/server?panel=<id>&cluster=<c>&namespace=<n>&name=<s>`
/// * `gameplane://widget/servers?panel=<id>`
class WidgetLink {
  const WidgetLink({
    required this.panelId,
    this.cluster,
    this.namespace,
    this.name,
  });

  /// The link of [uri], or null when it is not one of the above.
  static WidgetLink? parse(Uri? uri) {
    if (uri == null || uri.scheme != 'gameplane' || uri.host != 'widget') {
      return null;
    }
    final panel = uri.queryParameters['panel'];
    if (panel == null || panel.isEmpty) return null;
    switch (uri.path) {
      case '/servers':
        return WidgetLink(panelId: panel);
      case '/server':
        final name = uri.queryParameters['name'];
        if (name == null || name.isEmpty) return WidgetLink(panelId: panel);
        return WidgetLink(
          panelId: panel,
          cluster: uri.queryParameters['cluster'] ?? '',
          namespace: uri.queryParameters['namespace'] ?? '',
          name: name,
        );
    }
    return null;
  }

  final String panelId;
  final String? cluster;
  final String? namespace;

  /// The server to open; null opens the server list.
  final String? name;
}

/// A tap on a widget waiting for the screen that can act on it. The app puts
/// the link here after choosing the panel; the shell of that panel takes it
/// once. A link nobody took within [maxAge] is dropped, so signing in later
/// does not open a server out of the blue.
class WidgetLinkController extends ChangeNotifier {
  WidgetLinkController({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const Duration maxAge = Duration(seconds: 30);

  final DateTime Function() _now;
  WidgetLink? _pending;
  DateTime? _at;

  /// The link waiting for [panelId], without taking it.
  WidgetLink? peek(String panelId) {
    final link = _pending;
    final at = _at;
    if (link == null || at == null || link.panelId != panelId) return null;
    if (_now().difference(at) > maxAge) return null;
    return link;
  }

  /// Puts [link] up for the shell of its panel.
  void open(WidgetLink link) {
    _pending = link;
    _at = _now();
    notifyListeners();
  }

  /// Takes the link waiting for [panelId]; null when there is none.
  WidgetLink? take(String panelId) {
    final link = peek(panelId);
    if (link != null) {
      _pending = null;
      _at = null;
    }
    return link;
  }
}

/// Gives the [WidgetLinkController] to the tree.
class WidgetLinkScope extends InheritedNotifier<WidgetLinkController> {
  const WidgetLinkScope({
    required WidgetLinkController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static WidgetLinkController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<WidgetLinkScope>();
    assert(scope != null, 'no WidgetLinkScope above this widget');
    return scope!.notifier!;
  }
}
