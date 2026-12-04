import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/storage/panel_connection.dart';
import '../../core/storage/token_store.dart';
import '../panels/panels_controller.dart';

/// Signs this phone in to a panel with a username and password
/// (`PanelClient.signIn`, the panel's password session). A refusal shows
/// only the generic "Invalid credentials": it never says whether the account
/// exists.
class SignInController extends ChangeNotifier {
  SignInController({
    required this._panels,
    required this.address,
    this.existing,
    this._clientFactory = _defaultClient,
  });

  static PanelClient _defaultClient(Uri baseUrl) =>
      PanelClient(baseUrl: baseUrl);

  final PanelsController _panels;
  final PanelClient Function(Uri baseUrl) _clientFactory;

  /// Normalized panel address.
  final String address;

  /// The stored panel when signing in again, null for a new panel.
  final PanelConnection? existing;

  bool _busy = false;
  bool _invalidCredentials = false;
  bool _localDisabled = false;
  Object? _error;
  bool _disposed = false;

  bool get busy => _busy;

  /// The panel refused the username or password.
  bool get invalidCredentials => _invalidCredentials;

  /// The panel turned password sign-in off (`403`).
  bool get localDisabled => _localDisabled;

  /// Any other failure (unreachable, certificate, panel error).
  Object? get error => _error;

  /// Signs in; on success the session is stored and the panel shown, and
  /// the app moves to its server list.
  Future<void> submit({
    required String username,
    required String password,
  }) async {
    if (_busy || username.trim().isEmpty || password.isEmpty) return;
    _busy = true;
    _invalidCredentials = false;
    _localDisabled = false;
    _error = null;
    _notify();
    final base = parsePanelAddress(address);
    final client = _clientFactory(base);
    PanelSession? opened;
    try {
      final result = await client.signIn(
        username: username.trim(),
        password: password,
      );
      opened = result.session;
      final user = result.user;
      await _panels.completeSignIn(
        address: address,
        accountName: user.displayName.isNotEmpty
            ? user.displayName
            : user.username,
        // The panel has no route for its instance name: the host stands in.
        instanceName: base.host,
        username: username.trim(),
        session: result.session,
        existing: existing,
      );
    } on ApiError catch (e) {
      if (e.status == 401 || e.id.contains('invalid_credentials')) {
        _invalidCredentials = true;
      } else if (e.status == 403) {
        _localDisabled = true;
      } else {
        _error = e;
      }
    } on PanelException catch (e) {
      _error = e;
    } on Object catch (e) {
      // Storing the session failed: end the new session on the panel.
      _error = e;
      if (opened != null) {
        final session = opened;
        final closer = PanelClient(
          baseUrl: base,
          readSession: () async => session,
        );
        try {
          await closer.signOut();
        } on Object {
          // Best effort: the panel ends it at its 12 hour expiry.
        } finally {
          closer.close();
        }
      }
    } finally {
      client.close();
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
