import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The intertwined lines of the drafts between the iPhone and the Mac. They only decorate.
class RunningMateMark extends StatelessWidget {
  const RunningMateMark({super.key, required this.width});

  final double width;

  /// From left to right, evenly spread.
  static const _light = [
    '#35193e',
    '#701f5a',
    '#ad1759',
    '#e13342',
    '#f37651',
    '#f6b48f',
  ];
  static const _dark = [
    '#ad1759',
    '#ad1759',
    '#e13342',
    '#f37651',
    '#f37651',
    '#f6b48f',
  ];

  /// The same line nine times, each time a bit wider and lower.
  static final _lines = [
    for (var by = 20; by >= -20; by -= 5)
      '<path d="M${100 + by},${125 - by} '
          'Q${150 + by},${40 - by} ${200 - by},125 '
          'Q${250 - by},${210 + by} ${300 - by},${125 - by} '
          'Q${250 - by},${40 - by} ${200 - by},125 '
          'Q${150 + by},${210 + by} ${100 + by},${125 - by}"/>',
  ].join();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).brightness == Brightness.light
        ? _light
        : _dark;
    final stops = [
      for (final (index, color) in colors.indexed)
        '<stop offset="${index * 20}%" stop-color="$color"/>',
    ].join();
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="72 58 256 134"><defs>'
      '<linearGradient id="g" gradientUnits="userSpaceOnUse" x1="80" y1="125" x2="320" y2="125">'
      '$stops</linearGradient></defs>'
      '<g fill="none" stroke="url(#g)" stroke-width="2" stroke-linecap="round">$_lines</g></svg>',
      width: width,
      height: width * 134 / 256,
      excludeFromSemantics: true,
    );
  }
}
