/// What each daily value means, from `assets/value_explanations.json`. The desktop app can show the
/// same texts, so they are not among those in `texts.dart`.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import 'model.dart';

/// The texts about one kind of value.
class ValueExplanation {
  ValueExplanation._(Map<String, dynamic> texts)
    : summary = texts['summary'] as String,
      meaning = texts['meaning'] as String,
      calendar = texts['calendar'] as String,
      source = texts['source'] as String,
      note = texts['note'] as String;

  /// What is measured.
  final String summary;

  /// What it stands for.
  final String meaning;

  /// Where the column of a day begins.
  final String calendar;

  /// Where it comes from.
  final String source;

  /// The one peculiarity.
  final String note;
}

/// The explanations in one language, with what is the same for every value.
class ValueExplanations {
  ValueExplanations._(this._texts);

  static const asset = 'assets/value_explanations.json';

  /// Those of [language], `en`, `fr` or `de`.
  static Future<ValueExplanations> load(String language) async {
    // Without the cache, which would keep a load that never ended.
    final all = jsonDecode(await rootBundle.loadString(asset, cache: false));
    return ValueExplanations._(
      (all as Map<String, dynamic>)[language] as Map<String, dynamic>,
    );
  }

  final Map<String, dynamic> _texts;

  String _text(String key) => _texts[key] as String;

  String get meaningTitle => _text('meaningTitle');
  String get calendarTitle => _text('calendarTitle');
  String get low => _text('low');
  String get medium => _text('medium');
  String get monthHigh => _text('monthHigh');
  String get noValue => _text('noValue');
  String get numbersTitle => _text('numbersTitle');
  String get highest => _text('highest');
  String get lowest => _text('lowest');
  String get change => _text('change');
  String get sourceTitle => _text('sourceTitle');
  String get disclaimer => _text('disclaimer');

  ValueExplanation of(HealthKind kind) => ValueExplanation._(
    (_texts['values'] as Map<String, dynamic>)[kind.name]
        as Map<String, dynamic>,
  );
}
