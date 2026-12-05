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
/// panel from anything else. Release builds have no "trust anyway". The
/// edge build ([edgeBuild]) shows the refused certificate
/// ([untrustedCertificate]) and lets the user trust it for this address
/// ([trustCertificate]).
class AddPanelController extends ChangeNotifier {
  AddPanelController({
    this._probe = probePanel,
    this._probeTrusted = _probeWithPin,
  });

  static Future<PanelProbe> _probeWithPin(String address, String sha256) =>
      probePanel(address, trustedCertificate: sha256);

  final Future<PanelProbe> Function(String address) _probe;
  final Future<PanelProbe> Function(String address, String sha256)
  _probeTrusted;

  String _text = '';
  bool _busy = false;
  AddPanelProblem? _problem;
  bool _disposed = false;
  CertificateDetails? _untrusted;
  String? _trusted;
  String? _address;

  bool get busy => _busy;

  /// The normalized address last probed, or null.
  String? get address => _address;

  /// Edge build only: the certificate the panel showed when it was refused
  /// ([AddPanelProblem.certificateNotTrusted]). Always null in release
  /// builds.
  CertificateDetails? get untrustedCertificate =>
      edgeBuild && _problem == AddPanelProblem.certificateNotTrusted
      ? _untrusted
      : null;

  /// Edge build only: the fingerprint the user chose to trust for the typed
  /// address, passed on to sign-in. Always null in release builds.
  String? get trustedCertificate => edgeBuild ? _trusted : null;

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
    _untrusted = null;
    _trusted = null;
    _address = null;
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
    _address = address;
    _busy = true;
    _problem = null;
    _untrusted = null;
    _notify();
    try {
      final pin = trustedCertificate;
      final probe = pin == null
          ? await _probe(address)
          : await _probeTrusted(address, pin);
      if (!probe.isGameplane) {
        _problem = AddPanelProblem.notGameplane;
        return null;
      }
      return address;
    } on CertificateNotTrusted catch (e) {
      _problem = AddPanelProblem.certificateNotTrusted;
      // A pinned certificate that is refused again was replaced: the new one
      // is shown and must be trusted anew.
      _trusted = null;
      _untrusted = edgeBuild ? e.certificate : null;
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

  /// Edge build only: trusts [untrustedCertificate] for the typed address
  /// (after the user confirmed) and probes again. Returns like [submit];
  /// null at once in release builds.
  Future<String?> trustCertificate() async {
    final cert = untrustedCertificate;
    if (!edgeBuild || cert == null || _busy) return null;
    _trusted = cert.sha256;
    return submit();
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
