import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';

/// Why an address was refused on the Add panel screen.
enum AddPanelProblem {
  /// Not an https address: shown under the field, Continue stays disabled.
  notHttps,
  notGameplane,
  cannotReach,
  certificateNotTrusted,
  notAnswering,
}

/// Checks a typed address: https only, then `probePanel` tells a Gameplane
/// panel from anything else. There is no "trust anyway".
class AddPanelController extends ChangeNotifier {
  AddPanelController({this._probe = probePanel});

  final Future<PanelProbe> Function(String address) _probe;

  String _text = '';
  bool _busy = false;
  AddPanelProblem? _problem;
  bool _disposed = false;

  bool get busy => _busy;

  /// The problem to show: a field error ([AddPanelProblem.notHttps]) or a
  /// banner (the others).
  AddPanelProblem? get problem =>
      _isNotHttps(_text) ? AddPanelProblem.notHttps : _problem;

  /// Continue is enabled for a non-empty https (or scheme-less) address.
  bool get canContinue =>
      !_busy && _text.trim().isNotEmpty && !_isNotHttps(_text);

  static bool _isNotHttps(String text) {
    final t = text.trim().toLowerCase();
    if (!t.contains('://')) return false;
    return !t.startsWith('https://');
  }

  void textChanged(String text) {
    if (text == _text) return;
    _text = text;
    _problem = null;
    _notify();
  }

  /// Probes the address; returns its normalized form when it is a Gameplane
  /// panel, else null with [problem] set.
  Future<String?> submit() async {
    if (!canContinue) return null;
    final String address;
    try {
      address = parsePanelAddress(_text).toString();
    } on FormatException {
      _problem = AddPanelProblem.notHttps;
      _notify();
      return null;
    }
    _busy = true;
    _problem = null;
    _notify();
    try {
      final probe = await _probe(address);
      if (!probe.isGameplane) {
        _problem = AddPanelProblem.notGameplane;
        return null;
      }
      return address;
    } on CertificateNotTrusted {
      _problem = AddPanelProblem.certificateNotTrusted;
      return null;
    } on PanelNotAnswering {
      _problem = AddPanelProblem.notAnswering;
      return null;
    } on PanelException {
      _problem = AddPanelProblem.cannotReach;
      return null;
    } finally {
      _busy = false;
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
