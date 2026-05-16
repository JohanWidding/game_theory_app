import 'package:flutter_test/flutter_test.dart';
import 'package:game_theory_app/main.dart';

void main() {
  testWidgets('Home screen shows calculator list', (WidgetTester tester) async {
    await tester.pumpWidget(const GameTheoryApp());
    expect(find.text('Game Theory'), findsOneWidget);
    expect(find.text('Nash Equilibrium'), findsOneWidget);
  });
}
