import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'provider_service.dart';

/// Keeps the secrets in the keychain of this iPhone; they do not move to another one.
class IosProviderKeychain implements ProviderKeychain {
  const IosProviderKeychain([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _options = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  static String _key(String name) => 'provider_$name';

  @override
  Future<String?> read(String name) =>
      _storage.read(key: _key(name), iOptions: _options);

  @override
  Future<void> write(String name, String secret) =>
      _storage.write(key: _key(name), value: secret, iOptions: _options);

  @override
  Future<void> delete(String name) =>
      _storage.delete(key: _key(name), iOptions: _options);
}
