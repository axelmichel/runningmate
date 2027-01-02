import 'package:flutter/material.dart';

/// A button or row of the design whose function is still to come: it looks as designed, does
/// nothing, and VoiceOver calls it dimmed.
class WithoutFunction extends StatelessWidget {
  const WithoutFunction({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(button: true, enabled: false, child: child),
  );
}
