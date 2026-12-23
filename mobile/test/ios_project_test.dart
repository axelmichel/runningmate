import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The iOS build only runs on macOS; this checks what HealthKit needs in the project files.
void main() {
  String read(String path) => File('ios/$path').readAsStringSync();

  test('the HealthKit capability is in the entitlements', () {
    expect(
      read('Runner/Runner.entitlements'),
      matches(RegExp(r'<key>com\.apple\.developer\.healthkit</key>\s*<true/>')),
    );
  });

  test('every configuration of the Runner target uses the entitlements', () {
    final settings = RegExp(r'buildSettings = \{.*?\n\t\t\t\};', dotAll: true)
        .allMatches(read('Runner.xcodeproj/project.pbxproj'))
        .map((match) => match.group(0)!)
        .where(
          (settings) =>
              settings.contains('INFOPLIST_FILE = Runner/Info.plist;'),
        );
    expect(settings, hasLength(3));
    expect(
      settings,
      everyElement(
        contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'),
      ),
    );
  });

  test('says in English and German why it reads health data', () {
    final project = read('Runner.xcodeproj/project.pbxproj');
    // The app only reads, but App Store Connect can ask for the second one: the plugin can write.
    for (final key in [
      'NSHealthShareUsageDescription',
      'NSHealthUpdateUsageDescription',
    ]) {
      String? localized(String language) =>
          RegExp('"$key" = "(.+)";')
              .firstMatch(read('Runner/$language.lproj/InfoPlist.strings'))
              ?.group(1);
      final fallback = RegExp('<key>$key</key>\\s*<string>(.+)</string>')
          .firstMatch(read('Runner/Info.plist'))
          ?.group(1);
      expect(fallback, isNotNull, reason: key);
      expect(localized('en'), fallback, reason: key);
      expect(localized('de'), allOf(isNotNull, isNot(fallback)), reason: key);
    }
    for (final language in ['en', 'de']) {
      expect(project, contains('path = $language.lproj/InfoPlist.strings;'));
    }
  });
}
