import 'package:flutter/material.dart';

void main() => runApp(const CompanionApp());

/// Start screen of the companion app; pairing with the desktop app and Apple Health follow.
class CompanionApp extends StatelessWidget {
  const CompanionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RunningMate',
      theme: ThemeData(colorSchemeSeed: Colors.orange, useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('RunningMate')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Companion app is installed.\n\nPairing with RunningMate on your computer comes next.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
