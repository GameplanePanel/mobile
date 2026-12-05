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
/// ([trustCertificate]). An address already on the phone with a pinned
/// certificate is probed with that pin ([pinFor]).
class AddPanelController extends ChangeNotifier {
  AddPanelController({
    this._probe = probePanel,
    this._probeTrusted = _probeWithPin,
    PinnedCertificate? Function(String address)? pinFor,
  }) : _pinFor = pinFor;

  static Future<PanelProbe> _probeWithPin(
    String address,
    PinnedCertificate pin,
  ) => probePanel(address, trustedCertificate: pin);

  final Future<PanelProbe> Function(String address) _probe;
  final Future<PanelProbe> Function(String address, PinnedCertificate pin)
  _probeTrusted;

  /// The certificate pinned for a normalized address already on the phone.
  final PinnedCertificate? Function(String address)? _pinFor;

  String _text = '';
  bool _busy = false;
  AddPanelProblem? _problem;
  bool _disposed = false;
  CertificateDetails? _untrusted;
  PinnedCertificate? _trusted;
  PinnedCertificate? _probedPin;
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

  /// Edge build only: true when the refused certificate is the one already
  /// pinned for this address: it is trusted, but the chain or host check
  /// failed (it does not name this address, or it expired), so trusting it
  /// again would not help.
  bool get untrustedIsPinned {
    final cert = untrustedCertificate;
    return cert != null && cert.sha256 == _probedPin?.sha256;
  }

  /// Edge build only: the certificate the user chose to trust for the typed
  /// address, passed on to sign-in. Always null in release builds.
  PinnedCertificate? get trustedCertificate => edgeBuild ? _trusted : null;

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
    // The pin the user just chose, else the one stored for this address.
    final pin = edgeBuild ? _trusted ?? _pinFor?.call(address) : null;
    _probedPin = pin;
    _notify();
    try {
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
  /// (after the user confirmed the fingerprint [sha256] they were shown) and
  /// probes again. Returns like [submit]; null at once in release builds,
  /// and when [sha256] is not the fingerprint of the certificate refused
  /// last (the shown one is stale).
  Future<String?> trustCertificate(String sha256) async {
    final cert = untrustedCertificate;
    if (!edgeBuild || cert == null || _busy || cert.sha256 != sha256) {
      return null;
    }
    _trusted = cert.pin;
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
