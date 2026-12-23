import 'package:flutter/material.dart';

import '../health/health_controller.dart';
import '../health/model.dart';
import '../texts.dart';
import 'day_card.dart';
import 'inventory_screen.dart';
import 'messages.dart';
import 'workout_tile.dart';

/// Start screen: the recent workouts and, on a second tab, the daily values.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.health});

  final HealthController health;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('RunningMate'),
        actions: [
          IconButton(
            icon: const Icon(Icons.fact_check_outlined),
            tooltip: texts.inventoryTitle,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => InventoryScreen(source: widget.health.source),
              ),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.health,
        builder: (context, _) {
          final snapshot = widget.health.snapshot;
          final error = widget.health.error;
          if (snapshot == null && error == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return RefreshIndicator(
            onRefresh: widget.health.refresh,
            child: ListView(
              key: PageStorageKey(_tab),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (error != null) ReadError(error),
                if (snapshot != null)
                  ...(_tab == 0
                      ? _workouts(texts, snapshot)
                      : _days(texts, snapshot)),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.directions_run),
            label: texts.workouts,
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_today),
            label: texts.dailyValues,
          ),
        ],
      ),
    );
  }

  List<Widget> _workouts(Texts texts, HealthSnapshot snapshot) =>
      snapshot.workouts.isEmpty
      ? [NothingFound(texts.noWorkouts)]
      : [for (final workout in snapshot.workouts) WorkoutTile(workout)];

  List<Widget> _days(Texts texts, HealthSnapshot snapshot) =>
      snapshot.days.every((day) => day.isEmpty)
      ? [NothingFound(texts.noDailyValues)]
      : [for (final day in snapshot.days) DayCard(day)];
}
