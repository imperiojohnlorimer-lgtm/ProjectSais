import 'package:flutter_test/flutter_test.dart';

/// Opens every application card on the page. The Head's cards start closed
/// (name, status and date only), so a test that looks inside one taps it
/// open first.
Future<void> openApplicationCards(WidgetTester tester) async {
  final toggles = find.byTooltip('Show details');
  for (var i = 0; i < 50 && toggles.evaluate().isNotEmpty; i++) {
    await tester.ensureVisible(toggles.first);
    await tester.pumpAndSettle();
    await tester.tap(toggles.first);
    await tester.pumpAndSettle();
  }
}
