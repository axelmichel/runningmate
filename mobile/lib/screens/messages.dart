import 'package:flutter/material.dart';

import '../health/health_source.dart';
import '../texts.dart';

/// Says that there is nothing to show and how to grant access: Apple Health does not tell whether
/// access is missing or there is no data.
class NothingFound extends StatelessWidget {
  const NothingFound(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(Texts.of(context).accessHint),
        ],
      ),
    );
  }
}

/// Why Apple Health could not be read.
class ReadError extends StatelessWidget {
  const ReadError(this.error, {super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return Card(
      margin: const EdgeInsets.all(16),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(switch (error) {
          HealthAccessDenied() => texts.accessHint,
          HealthRequestFailed(:final reason?) =>
            '${texts.requestFailed}\n\n$reason',
          HealthRequestFailed() => texts.requestFailed,
          _ => '${texts.readFailed}\n\n$error',
        }),
      ),
    );
  }
}
