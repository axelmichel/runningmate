import 'package:flutter/services.dart';

/// Loads the font of the app: the one tests use otherwise is wider and only draws boxes.
Future<void> loadGeist() async {
  final loader = FontLoader('Geist');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Geist-$weight.ttf'));
  }
  await loader.load();
}
