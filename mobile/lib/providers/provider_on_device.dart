import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'provider_service.dart';

/// Keeps the credentials in the keychain of this iPhone; they do not move to another one.
class IosProviderKeychain implements ProviderKeychain {
  const IosProviderKeychain([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _options = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  static String _key(String provider) => 'provider_$provider';

  @override
  Future<String?> read(String provider) =>
      _storage.read(key: _key(provider), iOptions: _options);

  @override
  Future<void> write(String provider, String credentials) => _storage.write(
    key: _key(provider),
    value: credentials,
    iOptions: _options,
  );

  @override
  Future<void> delete(String provider) =>
      _storage.delete(key: _key(provider), iOptions: _options);
}
