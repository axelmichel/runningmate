import 'package:flutter/material.dart';

/// The title of a screen next to the back button. Long ones get smaller instead of being cut off.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text));
}
