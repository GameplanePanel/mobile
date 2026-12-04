import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Holds the `gpdev_` device token, keyed per panel id. The token is never
/// written anywhere else.
abstract class TokenStore {
  Future<String?> read(String panelId);
  Future<void> write(String panelId, String token);
  Future<void> delete(String panelId);

  /// Removes every stored token (leftovers of an earlier install).
  Future<void> clearAll();
}

/// [TokenStore] on the platform secure store: Android Keystore-backed
/// encrypted storage, iOS Keychain with first-unlock, this-device-only accessibility (never
/// carried by a backup to another phone).
class SecureTokenStore implements TokenStore {
  const SecureTokenStore({
    FlutterSecureStorage storage = const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  }) : _storage = storage;

  final FlutterSecureStorage _storage;

  static String _key(String panelId) => 'gameplane.panel.$panelId.token';

  @override
  Future<String?> read(String panelId) => _storage.read(key: _key(panelId));

  @override
  Future<void> write(String panelId, String token) =>
      _storage.write(key: _key(panelId), value: token);

  @override
  Future<void> delete(String panelId) => _storage.delete(key: _key(panelId));

  @override
  Future<void> clearAll() => _storage.deleteAll();
}
