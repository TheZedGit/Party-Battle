import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/phases.dart';

import 'actions_test.dart' as actions;
import 'words_test.dart' show tap;

void main() {
  test('every phase a game or tournament can publish has a Greek label', () {
    final names = <String>{'result'};
    for (final file in Directory('lib').listSync().whereType<File>()) {
      final source = file.readAsStringSync();
      if (!source.contains('LanFrame(')) continue;
      for (final match in RegExp(
        r'enum _(?:Step|Stage|Phase|Page) \{([^}]*)\}',
      ).allMatches(source)) {
        names.addAll(
          match[1]!.split(',').map((n) => n.trim()).where((n) => n.isNotEmpty),
        );
      }
    }
    expect(names, containsAll(['handoff', 'buzz', 'steal', 'briefing']));
    for (final name in names) {
      expect(phaseLabel(name), isNot(name), reason: name);
    }
    expect(phaseLabel('Αναμονή'), 'Αναμονή');
  });

  testWidgets('the shared screens learn which attempt is played', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActionGame(session: actions.Fixture('Head Guess')),
        ),
      ),
    );
    LanFrame frame() => t.widget<LanFrame>(find.byType(LanFrame));
    expect(frame().round, '1 / 4');
    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 45));
    await tap(t, 'Κλείδωμα σκορ');
    expect(frame().round, '2 / 4');
  });
}
