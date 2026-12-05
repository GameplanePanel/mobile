import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../session/session.dart';

/// One part of Home that the panel answers on its own: its last answer and
/// whether the last read failed. A failed read keeps the last answer.
class HomePart {
  J? data;
  Object? error;
  bool loading = false;

  bool get firstLoad => data == null && error == null;
}

/// The numbers of Home outside the server list: the clusters' nodes and
/// resources (`GET /fleet/inventory`, with `cluster:read`), the backups
/// (`GET /fleet/backups`, `backups:read`) and the latest audit entries
/// (`GET /admin/audit?limit=5`, `audit:read`). Each part is read only with
/// its right and on its own, so one failure leaves the others on show.
class HomeController extends ChangeNotifier {
  HomeController({required this.session});

  final PanelSession session;
  final HomePart inventory = HomePart();
  final HomePart backups = HomePart();
  final HomePart activity = HomePart();
  DateTime? _readAt;
  bool _disposed = false;

  Perms get perms => session.perms;
  bool get canInventory => perms.any('cluster:read');
  bool get canBackups => perms.any('backups:read');
  bool get canActivity => perms.global('audit:read');

  /// The panel could not be reached on the last read of any part.
  bool get offline =>
      [inventory, backups, activity].any((p) => p.error is CannotReachPanel);

  /// A part failed for another reason.
  Object? get error => [inventory, backups, activity]
      .map((p) => p.error)
      .where((e) => e != null && e is! CannotReachPanel)
      .firstOrNull;

  /// Reads again when the last read is older than [maxAge].
  Future<void> refreshIfOld({
    Duration maxAge = const Duration(seconds: 30),
  }) async {
    final at = _readAt;
    if (at != null && DateTime.now().difference(at) < maxAge) return;
    await refresh();
  }

  Future<void> refresh() async {
    if (!session.bound || !perms.known) return;
    _readAt = DateTime.now();
    final client = session.client;
    await Future.wait([
      if (canInventory)
        _read(inventory, () => client.call('GET', '/fleet/inventory')),
      if (canBackups)
        _read(backups, () => client.call('GET', '/fleet/backups')),
      if (canActivity)
        _read(
          activity,
          () => client.call('GET', '/admin/audit', query: const {'limit': '5'}),
        ),
    ]);
  }

  Future<void> _read(HomePart part, Future<J> Function() fetch) async {
    part.loading = true;
    _notify();
    try {
      part.data = await fetch();
      part.error = null;
    } on PanelException catch (e) {
      part.error = e;
      await session.handle(e);
    } finally {
      part.loading = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
