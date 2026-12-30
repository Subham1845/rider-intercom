import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rider_intercom/screens/home_screen.dart';

void main() {
  testWidgets('Home screen renders Create Ride and Join buttons', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: IntercomHomeScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RIDER INTERCOM'), findsOneWidget);
    expect(find.text('CREATE RIDE'), findsOneWidget);
    expect(find.text('JOIN WITH CODE'), findsOneWidget);
  });
}
