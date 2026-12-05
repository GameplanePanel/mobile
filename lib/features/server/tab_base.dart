import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import 'server_controller.dart';

/// Shared parts of the controllers of the round-3 server tabs: the
/// server's client and access, whether the tab is on show, and the
/// handling of a failed call (a `401` signs out; a `403` or `404` reads the
/// access again so a withdrawn tab goes away).
abstract class ServerTabController extends ChangeNotifier {
  ServerTabController({required this.client, required this.server});

  final PanelClient client;
  final ServerController server;
  bool _active = false;
  bool _disposed = false;

  ServerTarget get target => server.target;
  bool can(String action) => server.can(action);
  bool get active => _active;
  bool get disposed => _disposed;

  /// The access id that shows the tab, read again after a refusal.
  String get viewAction;

  /// Called when the tab is shown or hidden.
  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    if (active) unawaited(refresh());
    activeChanged();
  }

  /// Hook for a tab that polls.
  @protected
  void activeChanged() {}

  Future<void> refresh();

  /// [method] on the server route [suffix] (`/mods`, `/files/list`).
  Future<J> request(
    String method,
    String suffix, {
    Map<String, String>? query,
    Object? body,
  }) => client.onServer(target, method, suffix, query: query, body: body);

  /// Handles a failed call; returns the error to show (null when signed
  /// out).
  Future<Object?> failed(PanelException e, [String? action]) async {
    if (e is SignedOut) {
      await server.signOut();
      return null;
    }
    if (e is ApiError && (e.isForbidden || e.isNotFoundOrHidden)) {
      unawaited(server.stillCan(action ?? viewAction));
    }
    return e;
  }

  /// Runs [call]; on failure handles it and rethrows, so a sheet or a
  /// toast can show the reason.
  Future<T> guard<T>(Future<T> Function() call, [String? action]) async {
    try {
      return await call();
    } on PanelException catch (e) {
      await failed(e, action);
      rethrow;
    }
  }

  void notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
