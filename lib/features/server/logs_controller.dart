import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/log_view.dart';
import 'live_stream.dart';
import 'server_controller.dart';

/// Which log: the game's own log file, or the pod's container output.
enum LogSource { game, pod }

/// The Logs tab of one server: the live stream of the game or pod log
/// (`logs.live`), or pages of history (`logs.history`) when the stream is
/// not allowed or the server is not running.
class LogsController extends ChangeNotifier {
  LogsController({required this._client, required this._server}) {
    _server.addListener(_sync);
  }

  /// Lines kept in memory.
  static const int maxLines = 500;

  final PanelClient _client;
  final ServerController _server;

  LogSource _source = LogSource.game;
  final List<GpLogLine> _lines = <GpLogLine>[];
  List<GpLogLine>? _frozen;
  LiveStream? _stream;
  LiveStatus _status = LiveStatus.idle;
  String _query = '';
  bool _active = false;
  bool _disposed = false;
  bool _historyLoaded = false;
  bool _historyBusy = false;
  bool _reloadQueued = false;
  String? _older;
  Object? _error;
  int _epoch = 0;

  LogSource get source => _source;
  LiveStatus get status => _status;
  String get query => _query;

  /// The view is frozen on what was shown when the user paused.
  bool get paused => _frozen != null;
  Object? get error => _error;
  bool get historyBusy => _historyBusy;

  /// More history can be loaded.
  bool get hasOlder => _older != null;

  bool get canLive => _server.can(ServerActions.logsLive);
  bool get canHistory => _server.can(ServerActions.logsHistory);

  /// A pod exists to stream from: the server is neither stopped nor asleep.
  bool get serverUp {
    final server = _server.server;
    return server != null &&
        server.phase != 'Stopped' &&
        server.phase != 'Suspended' &&
        !server.asleep;
  }

  /// The tab shows the live stream (else history).
  bool get liveMode => canLive && serverUp;

  /// Lines to show: the paused snapshot or the live lines. A search marks
  /// the lines that match ([matches]) and keeps the others around them.
  List<GpLogLine> get visible => _frozen ?? _lines;

  /// The line contains the search text.
  bool matches(GpLogLine line) {
    final q = _query.trim().toLowerCase();
    return q.isNotEmpty && line.text.toLowerCase().contains(q);
  }

  /// How many shown lines match the search text.
  int get matchCount => visible.where(matches).length;

  /// Lines that came in since the view was paused.
  int get newLines => _newLines;
  int _newLines = 0;

  bool get hasLines => _lines.isNotEmpty;

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    if (!active && _status == LiveStatus.accessChanged) {
      // The notice was shown; the next visit reads the access again.
      _stream?.dispose();
      _stream = null;
      _status = LiveStatus.idle;
      _notify();
    }
    _sync();
  }

  void setSource(LogSource source) {
    if (_source == source) return;
    _source = source;
    _lines.clear();
    _frozen = null;
    _newLines = 0;
    _older = null;
    _historyLoaded = false;
    _error = null;
    _epoch++;
    _stream?.dispose();
    _stream = null;
    if (_status != LiveStatus.accessChanged) _status = LiveStatus.idle;
    _notify();
    _sync();
  }

  void setQuery(String query) {
    if (_query == query) return;
    _query = query;
    _notify();
  }

  void togglePaused() {
    _frozen = paused ? null : List<GpLogLine>.of(_lines);
    _newLines = 0;
    _notify();
  }

  void _sync() {
    if (_disposed) return;
    if (!_active ||
        !(canLive || canHistory) ||
        _status == LiveStatus.accessChanged) {
      _stream?.stop();
      return;
    }
    if (liveMode) {
      _startLive();
    } else {
      _stream?.stop();
      if (canHistory && !_historyLoaded) unawaited(_loadHistory(fresh: true));
    }
  }

  void _startLive() {
    if (_historyLoaded) {
      _lines.clear();
      _historyLoaded = false;
      _older = null;
    }
    final source = _source;
    final stream = _stream ??= LiveStream(
      open: () => _client.openStream(
        _server.target,
        source == LogSource.pod ? 'logs/pod' : 'logs',
        query: source == LogSource.pod
            ? const <String, String>{'from': 'end'}
            : const <String, String>{'tail': '$maxLines'},
      ),
      onFrame: _frame,
      onStatus: (status) {
        if (_disposed || status == _status) return;
        _status = status;
        _notify();
      },
      stillAllowed: () => _server.stillCan(ServerActions.logsLive),
      onSignedOut: () => _server.signOut(),
    );
    stream.start();
  }

  void _frame(String frame) {
    var text = frame;
    var kind = GpLineKind.normal;
    if (text.startsWith('{"kind"')) {
      // The panel's envelope for a failure, for example "agent unreachable".
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<Object?, Object?> && decoded['kind'] == 'err') {
          final body = decoded['body'];
          text = body is String ? body : '';
          kind = GpLineKind.error;
        }
      } on FormatException {
        // A log line that looks like JSON: shown as it is.
      }
    }
    for (final piece in text.replaceAll('\r', '').split('\n')) {
      if (piece.isEmpty) continue;
      if (paused) _newLines++;
      _lines.add(
        GpLogLine(
          piece,
          kind == GpLineKind.normal ? classifyLine(piece) : kind,
        ),
      );
    }
    if (_lines.length > maxLines) {
      _lines.removeRange(0, _lines.length - maxLines);
    }
    _notify();
  }

  /// Reads the newest page of history ([fresh]) or the next older one.
  Future<void> _loadHistory({required bool fresh}) async {
    if (_historyBusy) {
      // A new source (or a reload) asked while a page is in flight: read
      // again when it ends.
      if (fresh) _reloadQueued = true;
      return;
    }
    final epoch = _epoch;
    _historyBusy = true;
    _error = null;
    _notify();
    try {
      final page = await _client.logHistory(
        _server.target,
        pod: _source == LogSource.pod,
        before: fresh ? null : _older,
      );
      if (_disposed || epoch != _epoch) return;
      final older = <GpLogLine>[
        for (final l in page.text.replaceAll('\r', '').split('\n'))
          if (l.isNotEmpty) GpLogLine(l, classifyLine(l)),
      ];
      if (fresh) _lines.clear();
      _lines.insertAll(0, older);
      _older = page.before;
      _historyLoaded = true;
    } on SignedOut {
      await _server.signOut();
    } on ApiError catch (e) {
      if (e.isForbidden || e.isNotFoundOrHidden) {
        // The agent answers 404 when the log file is not there: that is not
        // a revocation. Only a changed access answer is.
        final allowed = await _server.stillCan(ServerActions.logsHistory);
        if (_disposed || epoch != _epoch) return;
        if (allowed) {
          _error = e;
        } else {
          _status = LiveStatus.accessChanged;
        }
      } else if (e.status == 409) {
        // The log changed under the cursor: start again from the end.
        _historyLoaded = false;
        _older = null;
        _error = e;
      } else {
        _error = e;
      }
    } on PanelException catch (e) {
      _error = e;
    } finally {
      _historyBusy = false;
      _notify();
      if (_reloadQueued && !_disposed) {
        _reloadQueued = false;
        _sync();
      }
    }
  }

  /// Loads the next older page of history.
  Future<void> loadOlder() => _loadHistory(fresh: false);

  /// Reads the history again from the end.
  Future<void> reloadHistory() => _loadHistory(fresh: true);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _server.removeListener(_sync);
    _stream?.dispose();
    super.dispose();
  }
}
