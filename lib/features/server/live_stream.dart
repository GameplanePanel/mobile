import 'dart:async';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';

/// Where a live view is.
enum LiveStatus {
  /// Not started or stopped on purpose.
  idle,
  connecting,
  live,

  /// The connection dropped; trying again.
  reconnecting,

  /// Connected again after a drop (shown for a few seconds).
  reconnected,

  /// The panel closed the stream because the user's access changed. The
  /// view does not reconnect by itself.
  accessChanged,
}

/// One live WebSocket of a server with its reconnect rules: after a drop it
/// asks [stillAllowed] first; when the answer is no (the panel closes
/// streams when access is revoked) it stops with
/// [LiveStatus.accessChanged] and never reconnects in a loop; otherwise it
/// retries after 1, 2, 4, 8 and then every 15 seconds.
class LiveStream {
  LiveStream({
    required this.open,
    required this.onFrame,
    required this.onStatus,
    required this.stillAllowed,
    this.onSignedOut,
  });

  /// Opens the socket (`PanelClient.openStream`).
  final Future<PanelSocket> Function() open;

  /// A text frame arrived.
  final void Function(String frame) onFrame;
  final void Function(LiveStatus status) onStatus;

  /// Whether the user may still use this stream (reads the access again).
  final Future<bool> Function() stillAllowed;
  final Future<void> Function()? onSignedOut;

  static const Duration _reconnectedShown = Duration(seconds: 3);
  static const Duration _stableAfter = Duration(seconds: 5);

  PanelSocket? _socket;
  Timer? _timer;
  Timer? _reconnectedTimer;
  int _generation = 0;
  bool _running = false;
  bool _disposed = false;
  Completer<void>? _wait;

  LiveStatus _last = LiveStatus.idle;

  bool get isOpen => _socket != null;

  void _emit(LiveStatus status) {
    _last = status;
    if (!_disposed) onStatus(status);
  }

  /// Connects and keeps the stream up until [stop].
  void start() {
    if (_running || _disposed) return;
    _running = true;
    unawaited(_loop(++_generation));
  }

  /// Closes the socket; no reconnect.
  void stop() {
    _running = false;
    _generation++;
    _timer?.cancel();
    _timer = null;
    _reconnectedTimer?.cancel();
    _reconnectedTimer = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.close());
    _finish(_wait);
    // A stream the panel closed stays shown as closed.
    if (_last != LiveStatus.accessChanged) _emit(LiveStatus.idle);
  }

  /// Sends a text frame; false when no socket is open.
  bool send(String text) {
    final socket = _socket;
    if (socket == null) return false;
    try {
      socket.send(text);
      return true;
    } on Object {
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    stop();
  }

  static void _finish(Completer<void>? completer) {
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  bool _current(int generation) =>
      _running && !_disposed && generation == _generation;

  Future<void> _loop(int generation) async {
    var attempt = 0;
    var wasLive = false;
    while (_current(generation)) {
      _emit(
        wasLive || attempt > 0
            ? LiveStatus.reconnecting
            : LiveStatus.connecting,
      );
      DateTime? connectedAt;
      try {
        final socket = await open();
        if (!_current(generation)) {
          await socket.close();
          return;
        }
        _socket = socket;
        connectedAt = DateTime.now();
        _announceConnected(wasLive);
        wasLive = true;
        final done = Completer<void>();
        _wait = done;
        final subscription = socket.messages.listen(
          (frame) {
            if (_current(generation)) onFrame(frame);
          },
          onError: (Object _) => _finish(done),
          onDone: () => _finish(done),
          cancelOnError: true,
        );
        await done.future;
        await subscription.cancel();
        _reconnectedTimer?.cancel();
        _reconnectedTimer = null;
        if (identical(_socket, socket)) _socket = null;
        unawaited(socket.close());
      } on SignedOut {
        _running = false;
        await onSignedOut?.call();
        return;
      } on Object {
        // Cannot reach the panel, a broken handshake and the like: a drop,
        // retry below.
        _reconnectedTimer?.cancel();
        _reconnectedTimer = null;
      }
      if (!_current(generation)) return;
      if (connectedAt != null &&
          DateTime.now().difference(connectedAt) > _stableAfter) {
        attempt = 0;
      }
      // The panel closes the stream when access is revoked; a stream that
      // dropped for another reason is opened again.
      if (!await _closeIfRevoked(generation)) return;
      final delay = Duration(seconds: attempt >= 4 ? 15 : 1 << attempt);
      attempt++;
      final pause = Completer<void>();
      _timer = Timer(delay, () => _finish(pause));
      _wait = pause;
      await pause.future;
    }
  }

  /// Returns false (after reporting access changed) when the user may no
  /// longer use the stream. The revocation is reported even when the stream
  /// was stopped meanwhile (the owner stops it as soon as the access is
  /// read), so the view can say why it closed.
  Future<bool> _closeIfRevoked(int generation) async {
    bool allowed;
    try {
      allowed = await stillAllowed();
    } on Object {
      allowed = true; // unknown: try again later
    }
    if (_disposed) return false;
    if (!allowed) {
      if (generation == _generation) _running = false;
      _emit(LiveStatus.accessChanged);
      return false;
    }
    return _current(generation);
  }

  void _announceConnected(bool reconnect) {
    if (!reconnect) {
      _emit(LiveStatus.live);
      return;
    }
    _emit(LiveStatus.reconnected);
    _reconnectedTimer?.cancel();
    _reconnectedTimer = Timer(_reconnectedShown, () {
      if (!_disposed && _socket != null) _emit(LiveStatus.live);
    });
  }
}
