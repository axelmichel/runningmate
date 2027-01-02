import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../texts.dart';
import '../widgets/app_card.dart';
import 'map_credits.dart';
import 'settings_parts.dart';

/// What the app is made of, and which version of it this is.
class AboutSection extends StatefulWidget {
  const AboutSection({super.key});

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  /// Version and build number; null until they are read, and if they cannot be.
  String? _version;

  @override
  void initState() {
    super.initState();
    unawaited(_readVersion());
  }

  Future<void> _readVersion() async {
    try {
      final app = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(
        () => _version = app.buildNumber.isEmpty
            ? app.version
            : '${app.version} (${app.buildNumber})',
      );
    } on Exception {
      // The row stays without a value.
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return Section(
      texts.about,
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            SettingsRow(texts.version, value: _version, isFirst: true),
            SettingsRow(texts.mapData, onTap: () => showMapCredits(context)),
            SettingsRow(
              texts.font,
              detail: _FontLicence.name,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const _FontLicence()),
              ),
            ),
            SettingsRow(
              texts.openSourceLicences,
              onTap: () => showLicensePage(context: context),
            ),
          ],
        ),
      ),
    );
  }
}

/// The licence of the font, its words as they are written.
class _FontLicence extends StatefulWidget {
  const _FontLicence();

  static const name = 'Geist · SIL Open Font License';

  @override
  State<_FontLicence> createState() => _FontLicenceState();
}

class _FontLicenceState extends State<_FontLicence> {
  /// The end of a line that was wrapped when the file was written: after a long one, before more
  /// text. The screen wraps by itself.
  static final _wrapped = RegExp(
    r'(?<=[^\n]{60}(?<!-))[ \t]*\r?\n(?=[^\r\n-])',
  );

  late final _text = rootBundle
      .loadString('assets/fonts/geist-LICENSE.txt')
      .then((text) => text.replaceAll(_wrapped, ' '));

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: Texts.of(context).font,
    subtitle: _FontLicence.name,
    children: [
      FutureBuilder<String>(
        future: _text,
        builder: (context, text) =>
            Text(text.data ?? '', style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );
}
