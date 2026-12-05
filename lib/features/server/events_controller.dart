import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import 'server_controller.dart';

/// The "Recent events" card of the Overview (`events.view`): Kubernetes
/// events about the server, newest first.
class EventsController extends ChangeNotifier {
  EventsController({required this._client, required this._server});

  /// Events shown in the card.
  static const int shown = 5;

  final PanelClient _client;
  final ServerController _server;

  List<ServerEvent> _events = const [];
  bool _loaded = false;
  bool _failed = false;
  bool _fetching = false;
  bool _disposed = false;

  List<ServerEvent> get events => _events.take(shown).toList();

  /// Every event the panel returned (the Events tab).
  List<ServerEvent> get all => _events;
  bool get loaded => _loaded;
  bool get failed => _failed;

  Future<void> refresh() async {
    if (_fetching || _disposed || !_server.can(ServerActions.eventsView)) {
      return;
    }
    _fetching = true;
    try {
      _events = await _client.serverEvents(_server.target);
      _failed = false;
    } on SignedOut {
      await _server.signOut();
    } on PanelException {
      _failed = true;
    } finally {
      _loaded = true;
      _fetching = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
