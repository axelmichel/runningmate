import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/main.dart';

void main() {
  testWidgets('start screen shows the app name', (tester) async {
    await tester.pumpWidget(const CompanionApp());
    expect(find.text('RunningMate'), findsOneWidget);
  });
}
