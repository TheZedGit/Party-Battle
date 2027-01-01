@TestOn('vm')
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/hub.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/screens.dart';
import 'package:party_battle/lan/wire.dart';
import 'package:party_battle/session.dart';

const _screen = MethodChannel('party_battle/screen');

// Use actual loopback sockets with the normal pinned certificate check.
class _SocketBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  final binding = _SocketBinding();
  var awake = false;

  setUp(() {
    awake = false;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_screen, (
      call,
    ) async {
      awake = call.arguments as bool;
      return null;
    });
  });
  tearDown(
    () =>
        binding.defaultBinaryMessenger.setMockMethodCallHandler(_screen, null),
  );

  testWidgets('a 90 second round stays awake, pause and result do not', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: SessionTable(
          session: Session(
            game: 'Head Guess',
            profile: 'Standard',
            teams: const ['Άλφα', 'Βήτα'],
            players: const [
              ['Α1', 'Α2'],
              ['Β1', 'Β2'],
            ],
            cards: const [
              {'id': 'lion', 'target': 'Λιοντάρι', 'kind': 'ζώο'},
              {'id': 'cat', 'target': 'Γάτα', 'kind': 'ζώο'},
            ],
            first: 0,
            finish: (_) {},
            seen: (_) {},
          ),
        ),
      ),
    );
    Future<void> press(String label) async {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pump();
    }

    await press('Έτοιμος');
    await press('Έναρξη');
    await t.pump(const Duration(seconds: 33));
    expect(awake, isTrue);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(awake, isFalse);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(awake, isFalse, reason: 'The pause cover still waits for a player.');
    await press('Συνέχεια');
    expect(awake, isTrue);

    await t.pump(const Duration(seconds: 90));
    await press('Κλείδωμα σκορ');
    for (var turn = 1; turn < 4; turn++) {
      await press('Έτοιμος');
      await press('Έναρξη');
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 90));
      expect(awake, isTrue);
      await press('Κλείδωμα σκορ');
    }
    await t.pump();
    expect(find.text('Ισοπαλία!'), findsOneWidget);
    expect(awake, isFalse);
  });

  testWidgets('host and connected phone stay awake until they disconnect', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await t.runAsync(() => lan.start('127.0.0.1'));
      await t.pump();
      expect(awake, isTrue);
      await t.runAsync(lan.stop);
      expect(awake, isFalse);

      // A bare server stands in for the other phone, so only the joining
      // screen can keep this one awake.
      final host = PhoneServer();
      var joined = false;
      await t.runAsync(
        () => host.start('127.0.0.1', (_, message) {
          joined = joined || message['type'] == 'join';
        }, (_) {}),
      );
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: LanMenu())));
      await t.tap(find.text('Σύνδεση'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'Άλεξ');
      await t.enterText(find.byType(TextField).last, host.address);
      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump();
        }
        expect(done(), isTrue);
      }

      // Start outside fake time so the real TLS handshake can complete.
      await t.runAsync(() => t.tap(find.text('Χειροκίνητη σύνδεση')));
      final confirm = find.text('Ο κωδικός ταιριάζει');
      await until(() => confirm.evaluate().isNotEmpty);
      await t.pump(const Duration(seconds: 1));
      expect(awake, isFalse);
      await t.tap(confirm);
      await until(() => joined);
      expect(awake, isTrue);
      await t.runAsync(host.close);
      await until(() => find.text('Σάρωση QR').evaluate().isNotEmpty);
      expect(awake, isFalse);
      await t.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
