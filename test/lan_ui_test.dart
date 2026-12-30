import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/screens.dart';

void main() {
  testWidgets('LAN recovery controls fit at double text size', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await t.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Padding(
              padding: EdgeInsets.all(24),
              child: LanMenu(stretch: true),
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    for (final s in ['Φιλοξενία LAN', 'Σύνδεση']) {
      expect(find.text(s).hitTestable(), findsOneWidget);
    }
  });
  testWidgets('desktop gallery hides native mobile LAN controls', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LanMenu())));
    expect(find.text('Σύνδεση'), findsNothing);
    expect(find.text('Φιλοξενία LAN'), findsNothing);
  });

  testWidgets('mobile join requires a name and a manual host address', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LanMenu())));
    expect(find.text('Φιλοξενία LAN'), findsOneWidget);
    await tester.tap(find.text('Σύνδεση'));
    await tester.pumpAndSettle();
    expect(find.text('Σύνδεση LAN'), findsOneWidget);

    await tester.tap(find.text('Σάρωση QR'));
    await tester.pump();
    expect(find.text('Γράψε πρώτα το ψευδώνυμό σου.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Άλεξ');
    await tester.tap(find.text('Χειροκίνητη σύνδεση'));
    await tester.pump();
    expect(
      find.text('Γράψε τη διεύθυνση Wi-Fi και τη θύρα του Host.'),
      findsOneWidget,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Σύνδεση'), findsOneWidget);
  });
}
