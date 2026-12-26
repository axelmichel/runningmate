import 'dart:async';

import 'package:flutter/material.dart';

import '../health/latest_read.dart';

/// Shows what [read] gives, once it does. It is read again when [changes] changes; what was read
/// before stays until then. Give it a key that says what is read, so that nothing older is shown
/// for something else.
class WhenRead<T extends Object> extends StatefulWidget {
  const WhenRead({
    super.key,
    required this.read,
    required this.changes,
    required this.builder,
  });

  final Future<T> Function() read;
  final int changes;

  /// Gets null until it is read, and why it could not be read if nothing was read before.
  final Widget Function(BuildContext context, T? value, Exception? error)
  builder;

  @override
  State<WhenRead<T>> createState() => _WhenReadState<T>();
}

class _WhenReadState<T extends Object> extends State<WhenRead<T>> {
  final _latest = LatestRead<T>();

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void didUpdateWidget(WhenRead<T> old) {
    super.didUpdateWidget(old);
    if (old.changes != widget.changes) unawaited(_read());
  }

  Future<void> _read() async {
    await _latest.run(widget.read);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _latest.value,
    _latest.value == null ? _latest.error : null,
  );
}
