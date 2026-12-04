import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The panel's password session: the `gameplane_session` cookie value, the
/// CSRF token that every mutation echoes in `X-Gameplane-CSRF`, and when the
/// sign-in happened (the panel ends a session 12 hours after sign-in).
class PanelSession {
  const PanelSession({
    required this.sessionToken,
    required this.csrf,
    required this.signedInAt,
  });

  factory PanelSession.fromJson(Map<String, Object?> json) => PanelSession(
    sessionToken: json['sessionToken']! as String,
    csrf: json['csrf']! as String,
    signedInAt: DateTime.parse(json['signedInAt']! as String),
  );

  final String sessionToken;
  final String csrf;
  final DateTime signedInAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'sessionToken': sessionToken,
    'csrf': csrf,
    'signedInAt': signedInAt.toUtc().toIso8601String(),
  };
}

/// Holds the [PanelSession] of each panel, keyed per panel id. The session is
/// never written anywhere else.
abstract class TokenStore {
  Future<PanelSession?> read(String panelId);
  Future<void> write(String panelId, PanelSession session);
  Future<void> delete(String panelId);

  /// Removes every stored session (leftovers of an earlier install).
  Future<void> clearAll();
}

/// [TokenStore] on the platform secure store: Android Keystore-backed
/// encrypted storage, iOS Keychain with first-unlock, this-device-only accessibility (never
/// carried by a backup to another phone). The session is stored as JSON.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore({
    this._storage = const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  });

  final FlutterSecureStorage _storage;

  static String _key(String panelId) => 'gameplane.panel.$panelId.token';

  @override
  Future<PanelSession?> read(String panelId) async {
    final text = await _storage.read(key: _key(panelId));
    if (text == null) return null;
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map<Object?, Object?>) return null;
      return PanelSession.fromJson(decoded.cast());
    } on Object {
      // An entry of an older format or a damaged one: signed out.
      return null;
    }
  }

  @override
  Future<void> write(String panelId, PanelSession session) =>
      _storage.write(key: _key(panelId), value: jsonEncode(session.toJson()));

  @override
  Future<void> delete(String panelId) => _storage.delete(key: _key(panelId));

  @override
  Future<void> clearAll() => _storage.deleteAll();
}
