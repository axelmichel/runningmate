import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/mac/mac_on_device.dart';
import 'package:runningmate_companion/theme/colors.dart';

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

  test('starts on the background of the app in light and dark', () {
    final set = jsonDecode(
      read('Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json'),
    ) as Map<String, dynamic>;
    final colors = {
      for (final entry
          in (set['colors'] as List<dynamic>).cast<Map<String, dynamic>>())
        entry.containsKey('appearances'): Color.from(
          alpha: 1,
          red: int.parse(entry['color']['components']['red'] as String) / 255,
          green:
              int.parse(entry['color']['components']['green'] as String) / 255,
          blue: int.parse(entry['color']['components']['blue'] as String) / 255,
        ).toARGB32(),
    };
    expect(colors, {
      false: AppColors.light.background.toARGB32(),
      true: AppColors.dark.background.toARGB32(),
    });
    // The launch screen, and the view of Flutter until its first frame.
    for (final storyboard in ['LaunchScreen', 'Main']) {
      expect(
        read('Runner/Base.lproj/$storyboard.storyboard'),
        contains('<color key="backgroundColor" name="LaunchBackground"/>'),
        reason: storyboard,
      );
    }
  });

  test('may look for what the Mac announces', () {
    final services = RegExp(
      r'<key>NSBonjourServices</key>\s*<array>(.*?)</array>',
      dotAll: true,
    ).firstMatch(read('Runner/Info.plist'))?.group(1);
    expect(
      services,
      matches('^\\s*<string>${BonjourFinder.serviceType}</string>\\s*\$'),
    );
  });

  test('has the sign-in page that the app asks for', () {
    // In its folder, and compiled for the app like the others.
    final project = read('Runner.xcodeproj/project.pbxproj');
    Matcher occurs(String file) =>
        hasLength('$file '.allMatches(project).length);
    expect('SignInPage.swift '.allMatches(project), isNotEmpty);
    expect(
      'SignInPage.swift '.allMatches(project),
      occurs('AppDelegate.swift'),
    );
    final page = read('Runner/SignInPage.swift');
    expect(page, contains('name: "runningmate/sign_in_page"'));
    expect(page, contains('.nonPersistent()'));
    // What `sign_in_page.dart` sends and understands.
    for (final name in [
      'url',
      'returnTo',
      'endsAt',
      'successTitle',
      'title',
      'note',
      'script',
    ]) {
      expect(page, contains('arguments["$name"]'));
    }
    // What it shows of them, and that the script runs.
    expect(page, contains('heading: title, note: note, script: script'));
    expect(page, contains('title = heading'));
    expect(page, contains('label.text = heading'));
    expect(page, contains('navigationItem.titleView = label'));
    expect(page, contains('noteLabel.text = note'));
    expect(page, contains('noteRow.addArrangedSubview(noteLabel)'));
    expect(page, contains('arrangedSubviews: [noteRow, webView]'));
    expect(
      page,
      contains('noteRow.isHidden = webView.url?.host != start.host'),
    );
    expect(
      page,
      matches(
        RegExp(
          r'addUserScript\(\s*WKUserScript\(source: script, injectionTime: \.atDocumentEnd',
        ),
      ),
    );
    expect(page, contains('    layOut()\n'));
    expect(page, contains('    showHeading()\n'));
    expect(page, contains('end(with: ["ticket": ticket])'));
    expect(page, contains('end(with: ["page": '));
    expect(read('Runner/AppDelegate.swift'), contains('SignInPage.register('));
    // The browser for providers that lead back to the app.
    expect(page, contains('call.method == "browse"'));
    for (final name in ['url', 'scheme']) {
      expect(
        page.substring(page.indexOf('class SignInBrowser')),
        contains('arguments["$name"]'),
      );
    }
    expect(page, contains('prefersEphemeralWebBrowserSession = true'));
  });

  test('opens the pages that the app asks for', () {
    final delegate = read('Runner/AppDelegate.swift');
    expect(delegate, contains('registerOpenLink(with: registrar.messenger())'));
    expect(delegate, contains('name: "runningmate/open_link"'));
    expect(delegate, contains('call.method == "open"'));
    expect(delegate, contains('UIApplication.shared.open(url'));
  });

  test('says in English, French and German why it reads health data and looks for the Mac', () {
    final project = read('Runner.xcodeproj/project.pbxproj');
    // The app only reads, but App Store Connect can ask for the second one: the plugin can write.
    for (final key in [
      'NSHealthShareUsageDescription',
      'NSHealthUpdateUsageDescription',
      'NSLocalNetworkUsageDescription',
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
      final others = [localized('fr'), localized('de')];
      expect(others, everyElement(isNotNull), reason: key);
      expect({fallback, ...others}, hasLength(3), reason: key);
    }
    for (final language in ['en', 'fr', 'de']) {
      // The file, its place in the group of the languages, and that the project knows it.
      final file = RegExp(
        '(\\w+) /\\* $language \\*/ = .*path = $language.lproj/InfoPlist.strings;',
      ).firstMatch(project)?.group(1);
      expect(file, isNotNull, reason: language);
      expect('$file /* '.allMatches(project), hasLength(2), reason: language);
      expect(project, matches(RegExp('knownRegions = [^)]*\\b$language,')));
      expect(
        read('Runner/Info.plist'),
        matches(
          RegExp(
            '<key>CFBundleLocalizations</key>\\s*<array>[^/]*(/string>[^/]*)*<string>$language<',
          ),
        ),
      );
    }
  });
}
