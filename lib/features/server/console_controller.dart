import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/log_view.dart';
import 'live_stream.dart';
import 'server_controller.dart';

/// Why a command was not sent.
enum CommandProblem {
  /// The text has a line break or another control character.
  refused,

  /// No open connection.
  notConnected,
}

final RegExp _controlCharacters = RegExp(r'[\x00-\x08\x0A-\x1F\x7F]');
final RegExp _unfinishedEscape = RegExp(r'\x1B(?:\[[0-9;?]*[ -/]*)?$');
final RegExp _ansiSequences = RegExp(
  r'\x1B\[[0-9;?]*[ -/]*[@-~]|\x1B[@-Z\\-_]',
);

/// The console of one server: a live stream to
/// `/ws/servers/{name}/console` (RCON lines) or `/console-pty` (a pod
/// terminal), by the game's console mode. Needs `console.send`, which is
/// also what the panel checks on the socket.
class ConsoleController extends ChangeNotifier {
  ConsoleController({required this._client, required this._server}) {
    _server.addListener(_sync);
  }

  /// Lines kept for the screen.
  static const int maxLines = 500;

  final PanelClient _client;
  final ServerController _server;

  final List<GpLogLine> _lines = <GpLogLine>[];
  LiveStream? _stream;
  ConsoleMode? _mode;
  bool _loadingMode = false;
  LiveStatus _status = LiveStatus.idle;
  bool _active = false;
  bool _disposed = false;
  CommandProblem? _problem;
  String _partial = '';

  /// One decoder per connection, so a character split between two frames
  /// is not lost; [_decoded] collects what it produces.
  ByteConversionSink? _decoder;
  final StringBuffer _decoded = StringBuffer();

  /// The start of an escape sequence that ended a frame.
  String _escapeCarry = '';

  List<GpLogLine> get lines => _lines;
  LiveStatus get status => _status;

  /// The mode of the game's console; null until read.
  ConsoleMode? get mode => _mode;
  CommandProblem? get problem => _problem;

  /// The server is running (not stopped, starting, sleeping or failed), so
  /// a console can connect.
  bool get serverRunning {
    final server = _server.server;
    return server != null && server.phase == 'Running' && !server.asleep;
  }

  /// A command can be sent now.
  bool get canSend =>
      _status == LiveStatus.live || _status == LiveStatus.reconnected;

  /// Shown on screen (tab selected, app in the foreground): the stream is
  /// open only then.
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
    unawaited(_sync());
  }

  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    _notify();
  }

  Future<void> _sync() async {
    if (_disposed) return;
    final want =
        _active &&
        serverRunning &&
        _server.can(ServerActions.consoleSend) &&
        _status != LiveStatus.accessChanged;
    if (!want) {
      _stream?.stop();
      _notify();
      return;
    }
    if (_mode == null) {
      if (_loadingMode) return;
      _loadingMode = true;
      try {
        _mode = await _client.consoleMode(_server.target);
      } on SignedOut {
        await _server.signOut();
        return;
      } on ApiError {
        // The user may not read the template: RCON, as the dashboard does.
        _mode = ConsoleMode.rcon;
      } on PanelException {
        // Cannot reach the panel and the like: the mode stays unknown and
        // is read again on the next change of the server.
      } finally {
        _loadingMode = false;
      }
      if (_disposed) return;
      _notify();
      if (_mode == null) return;
      unawaited(_sync());
      return;
    }
    if (_mode == ConsoleMode.none) {
      _notify();
      return;
    }
    final stream = _stream ??= LiveStream(
      open: () => _client.openStream(
        _server.target,
        _mode == ConsoleMode.pty ? 'console-pty' : 'console',
      ),
      onFrame: _frame,
      onStatus: _setStatus,
      stillAllowed: () => _server.stillCan(ServerActions.consoleSend),
      onSignedOut: () => _server.signOut(),
    );
    stream.start();
  }

  void _setStatus(LiveStatus status) {
    if (_disposed || status == _status) return;
    if (status == LiveStatus.connecting ||
        status == LiveStatus.reconnecting ||
        status == LiveStatus.idle) {
      _resetDecoder();
    }
    if (status == LiveStatus.reconnected && _lines.isNotEmpty) {
      // One line marks where lines may be missing.
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      _lines.add(
        GpLogLine(
          '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
          GpLineKind.gap,
        ),
      );
      if (_lines.length > maxLines) {
        _lines.removeRange(0, _lines.length - maxLines);
      }
    }
    _status = status;
    _notify();
  }

  void _resetDecoder() {
    _decoder?.close();
    _decoder = null;
    _decoded.clear();
    _escapeCarry = '';
  }

  String _decodeChunk(List<int> bytes) {
    (_decoder ??= const Utf8Decoder(
      allowMalformed: true,
    ).startChunkedConversion(_TextSink(_decoded.write))).add(bytes);
    final text = '$_escapeCarry$_decoded';
    _decoded.clear();
    // An escape sequence cut by the frame border waits for the next frame.
    final cut = _unfinishedEscape.firstMatch(text);
    if (cut == null) {
      _escapeCarry = '';
      return text.replaceAll(_ansiSequences, '');
    }
    _escapeCarry = text.substring(cut.start);
    return text.substring(0, cut.start).replaceAll(_ansiSequences, '');
  }

  void _frame(String frame) {
    final Object? decoded;
    try {
      decoded = jsonDecode(frame);
    } on FormatException {
      return;
    }
    if (decoded is! Map<Object?, Object?>) return;
    final kind = decoded['kind'];
    final body = decoded['body'];
    if (body is! String) return;
    switch (kind) {
      case 'out':
        _addText(body, partial: false, error: false);
      case 'stdout':
        try {
          _addText(_decodeChunk(base64Decode(body)), partial: true);
        } on FormatException {
          return;
        }
      case 'err':
        _addText(body, partial: false, error: true);
    }
  }

  void _addText(String text, {required bool partial, bool error = false}) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final pieces = (partial ? '$_partial$normalized' : normalized).split('\n');
    // A frame of whole lines (an error) leaves a pending terminal line alone.
    if (partial) _partial = pieces.removeLast();
    if (!partial && pieces.isNotEmpty && pieces.last.isEmpty) {
      pieces.removeLast();
    }
    for (final piece in pieces) {
      _lines.add(
        GpLogLine(piece, error ? GpLineKind.error : classifyLine(piece)),
      );
    }
    if (_lines.length > maxLines) {
      _lines.removeRange(0, _lines.length - maxLines);
    }
    _notify();
  }

  /// Sends one command. Returns null when it went out, else why not.
  CommandProblem? send(String text) {
    final command = text.trim();
    if (command.isEmpty) return null;
    if (_controlCharacters.hasMatch(command)) {
      _problem = CommandProblem.refused;
      _notify();
      return _problem;
    }
    final String frame;
    if (_mode == ConsoleMode.pty) {
      frame = jsonEncode(<String, Object?>{
        'kind': 'stdin',
        'body': base64Encode(utf8.encode('$command\n')),
      });
    } else {
      frame = jsonEncode(<String, Object?>{'kind': 'cmd', 'body': command});
    }
    if (!(_stream?.send(frame) ?? false)) {
      _problem = CommandProblem.notConnected;
      _notify();
      return _problem;
    }
    _problem = null;
    // A terminal echoes what it is given; RCON does not.
    if (_mode != ConsoleMode.pty) {
      _lines.add(GpLogLine(command, GpLineKind.command));
    }
    _notify();
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _server.removeListener(_sync);
    _stream?.dispose();
    _resetDecoder();
    super.dispose();
  }
}

/// Collects the text a chunked decoder produces.
class _TextSink implements Sink<String> {
  _TextSink(this._onText);

  final void Function(String text) _onText;

  @override
  void add(String data) => _onText(data);

  @override
  void close() {}
}
