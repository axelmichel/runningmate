import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'https_mac_link.dart';
import 'mac_link.dart';

/// The real ones; the only file that uses the plugins for the Mac.
final macOnDevice = (
  finder: const BonjourFinder(),
  keychain: const IosKeychain(),
  connect: HttpsMacLink.new,
);

/// Finds Macs by Bonjour; `NSBonjourServices` in `Info.plist` names the same type.
class BonjourFinder implements MacFinder {
  const BonjourFinder();

  static const serviceType = '_runningmate._tcp';

  @override
  Stream<MacAddress> search() {
    BonsoirDiscovery? discovery;
    StreamSubscription<BonsoirDiscoveryEvent>? events;
    late final StreamController<MacAddress> found;
    void failed(Object error) {
      if (!found.isClosed) found.addError(MacUnreachable(error));
    }

    Future<void> start() async {
      try {
        final search = discovery = BonsoirDiscovery(
          type: serviceType,
          printLogs: false,
        );
        await search.initialize();
        if (found.isClosed) return;
        events = search.eventStream!.listen((event) {
          switch (event) {
            case BonsoirDiscoveryServiceFoundEvent(:final service):
              search.serviceResolver.resolveService(service);
            case BonsoirDiscoveryServiceResolvedEvent(:final service):
              if (addressOf(service) case final address?) found.add(address);
            default:
          }
        }, onError: failed);
        await search.start();
      } on PlatformException catch (error) {
        failed(error);
      }
    }

    found = StreamController(
      onListen: start,
      onCancel: () async {
        await events?.cancel();
        final search = discovery;
        if (search != null && search.isReady && !search.isStopped) {
          await search.stop();
        }
      },
    );
    return found.stream;
  }

  /// Null for a service that is not announced as agreed. The Mac only listens on IPv4.
  static MacAddress? addressOf(BonsoirService service) {
    final id = service.attributes['id'];
    final hosts = [
      for (final address in service.hostAddresses)
        if (InternetAddress.tryParse(address)?.type == InternetAddressType.IPv4)
          address,
    ];
    return id == null || hosts.isEmpty || service.attributes['v'] != '1'
        ? null
        : (id: id, hosts: hosts, port: service.port);
  }
}

/// Keeps the paired Mac in the keychain of this iPhone; it does not move to another one.
class IosKeychain implements MacKeychain {
  const IosKeychain([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _key = 'paired_mac';
  static const _options = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  @override
  Future<PairedMac?> read() async {
    final stored = await _storage.read(key: _key, iOptions: _options);
    if (stored == null) return null;
    return switch (jsonDecode(stored)) {
      {
        'id': final String id,
        'fingerprint': final String fingerprint,
        'token': final String token,
      } =>
        PairedMac(
          id: id,
          fingerprint: base64.decode(fingerprint),
          token: base64.decode(token),
        ),
      _ => null,
    };
  }

  @override
  Future<void> write(PairedMac mac) => _storage.write(
    key: _key,
    value: jsonEncode({
      'id': mac.id,
      'fingerprint': base64.encode(mac.fingerprint),
      'token': base64.encode(mac.token),
    }),
    iOptions: _options,
  );

  @override
  Future<void> delete() => _storage.delete(key: _key, iOptions: _options);
}
