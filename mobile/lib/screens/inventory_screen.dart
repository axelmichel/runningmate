import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_source.dart';
import '../health/inventory.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/screen_title.dart';
import 'messages.dart';
import 'value_row.dart';

/// What each app and device wrote to Apple Health, counted anew each time the screen opens.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.source});

  final HealthSource source;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  StreamSubscription<Inventory>? _reading;
  Inventory? _inventory;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    _reading?.cancel();
    super.dispose();
  }

  /// Starts counting; the progress bar shows how far it is.
  Future<void> _read() async {
    unawaited(_reading?.cancel());
    setState(() => _error = null);
    _reading = readInventory(widget.source).listen(
      (inventory) => setState(() => _inventory = inventory),
      onError: (Object error) => setState(() => _error = error),
      cancelOnError: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final inventory = _inventory;
    final error = _error;
    final counting = error == null ? inventory?.counting : null;
    return Scaffold(
      appBar: AppBar(title: ScreenTitle(texts.inventoryTitle)),
      body: RefreshIndicator(
        onRefresh: _read,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (counting != null) ...[
              const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(texts.counting(counting)),
              ),
            ],
            if (error != null) ...[
              ReadError(error),
              if (inventory?.counting case final failed?)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(texts.countingStopped(failed)),
                ),
            ],
            if (inventory != null) ...[
              if (inventory.counting == null && inventory.sources.isEmpty)
                NothingFound(texts.noEntries),
              for (final source in inventory.sources) _SourceCard(source),
            ],
          ],
        ),
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard(this.source);

  final SourceInventory source;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              source.sourceName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final kind in HealthKind.values)
              if (source.counts[kind] case final count?) ...[
                ValueRow(texts.kindName(kind), texts.number(count)),
                if (kind == HealthKind.workouts)
                  if (source.workoutsWithRoute case final withRoute?)
                    Text(
                      '${texts.withRoute(withRoute)} · '
                      '${texts.withoutRoute(count - withRoute)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
              ],
          ],
        ),
      ),
    );
  }
}
