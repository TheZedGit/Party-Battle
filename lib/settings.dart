import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'credits.dart';
import 'cue_flash.dart';
import 'voice/session.dart';

enum GameCue { correct, wrong, timeout, power, reward, warning }

class GameSettings {
  const GameSettings({
    this.theme = ThemeMode.system,
    this.sound = true,
    this.haptic = true,
    this.finalVibration = false,
  });

  final ThemeMode theme;
  final bool sound;
  final bool haptic;
  final bool finalVibration;
}

abstract interface class SettingsStore {
  Future<GameSettings> read();
  Future<void> write(GameSettings value);
}

class SqliteSettingsStore implements SettingsStore {
  SqliteSettingsStore._(this._database);

  static const _platform = MethodChannel('party_battle/save');
  static const _table = 'preferences';
  final Database _database;

  static Future<SqliteSettingsStore?> open() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }
    final directory = await _platform.invokeMethod<String>('directory');
    if (directory == null || directory.isEmpty) {
      throw StateError('Private save directory is unavailable.');
    }
    return openAt(databaseFactory, path.join(directory, 'settings.sqlite'));
  }

  static Future<SqliteSettingsStore> openAt(
    DatabaseFactory factory,
    String filename,
  ) async {
    final database = await factory.openDatabase(
      filename,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute("""
            CREATE TABLE $_table (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              theme TEXT NOT NULL,
              sound INTEGER NOT NULL,
              haptic INTEGER NOT NULL,
              final_vibration INTEGER NOT NULL
            )
          """);
        },
      ),
    );
    return SqliteSettingsStore._(database);
  }

  @override
  Future<GameSettings> read() async {
    final rows = await _database.query(_table);
    if (rows.isEmpty) return const GameSettings();
    final row = rows.single;
    return GameSettings(
      theme: switch (row['theme']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      sound: row['sound'] != 0,
      haptic: row['haptic'] != 0,
      finalVibration: row['final_vibration'] == 1,
    );
  }

  @override
  Future<void> write(GameSettings value) async {
    await _database.insert(_table, {
      'id': 1,
      'theme': value.theme.name,
      'sound': value.sound ? 1 : 0,
      'haptic': value.haptic ? 1 : 0,
      'final_vibration': value.finalVibration ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> close() => _database.close();
}

class SettingsController extends ChangeNotifier {
  SettingsController({SettingsStore? store}) : _store = store;

  final SettingsStore? _store;
  GameSettings _value = const GameSettings();
  bool _storageFailed = false;
  Future<void> _writes = Future<void>.value();
  bool _disposed = false;

  GameSettings get value => _value;
  bool get storageFailed => _storageFailed;

  static Future<SettingsController> load(
    Future<SettingsStore?> Function() open,
  ) async {
    SettingsStore? store;
    try {
      store = await open();
      return SettingsController(store: store)
        .._value = await store?.read() ?? const GameSettings();
    } catch (_) {
      return SettingsController(store: store).._storageFailed = true;
    }
  }

  Future<void> setTheme(ThemeMode theme) => _update(theme: theme);
  Future<void> setSound(bool enabled) => _update(sound: enabled);
  Future<void> setHaptic(bool enabled) => _update(haptic: enabled);
  Future<void> setFinalVibration(bool enabled) =>
      _update(finalVibration: enabled);

  Future<void> _update({
    ThemeMode? theme,
    bool? sound,
    bool? haptic,
    bool? finalVibration,
  }) {
    final snapshot = GameSettings(
      theme: theme ?? _value.theme,
      sound: sound ?? _value.sound,
      haptic: haptic ?? _value.haptic,
      finalVibration: finalVibration ?? _value.finalVibration,
    );
    _value = snapshot;
    final store = _store;
    if (store != null) {
      _writes = _writes.then((_) async {
        var failed = false;
        try {
          await store.write(snapshot);
        } catch (_) {
          failed = true;
        }
        if (_storageFailed != failed) {
          _storageFailed = failed;
          if (!_disposed) notifyListeners();
        }
      });
    }
    notifyListeners();
    return _writes;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class SettingsScope extends InheritedNotifier<SettingsController> {
  const SettingsScope({
    super.key,
    required SettingsController controller,
    required super.child,
  }) : super(notifier: controller);

  static SettingsController? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()?.notifier;
}

const _feedback = MethodChannel('party_battle/feedback');

void playCue(BuildContext context, GameCue cue) {
  if (!context.mounted) return;
  if (cue == GameCue.correct || cue == GameCue.wrong) {
    CueFlash.show(context, correct: cue == GameCue.correct);
  }
  final value = context
      .getInheritedWidgetOfExactType<SettingsScope>()
      ?.notifier
      ?.value;
  if (value == null) return;
  final warning = cue == GameCue.warning;
  final sound = !warning && value.sound;
  final haptic = value.haptic && (!warning || value.finalVibration);
  if (!sound && !haptic) return;
  unawaited(_play(cue, sound: sound, haptic: haptic));
}

Future<void> _play(
  GameCue cue, {
  required bool sound,
  required bool haptic,
}) async {
  try {
    await _feedback.invokeMethod<void>('play', {
      'cue': cue.name,
      'sound': sound,
      'haptic': haptic,
    });
  } catch (_) {
    // Feedback can be unavailable on this device.
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const _cues = {
    GameCue.correct: 'Σωστή απάντηση',
    GameCue.wrong: 'Λάθος απάντηση',
    GameCue.timeout: 'Λήξη χρόνου',
    GameCue.power: 'Χρήση δύναμης',
    GameCue.reward: 'Ανταμοιβή',
  };

  @override
  Widget build(BuildContext context) {
    final controller = SettingsScope.watch(context);
    final settings = controller?.value ?? const GameSettings();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ρυθμίσεις')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (controller?.storageFailed ?? false)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'Οι αλλαγές ισχύουν μέχρι να κλείσει η εφαρμογή. '
                          'Η αποθήκευση ρυθμίσεων δεν είναι διαθέσιμη.',
                          style: TextStyle(color: scheme.error),
                        ),
                      ),
                    ),
                  _SettingsSection(
                    title: 'Εμφάνιση',
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final (mode, label) in const [
                              (ThemeMode.system, 'Συστήματος'),
                              (ThemeMode.light, 'Ανοιχτό'),
                              (ThemeMode.dark, 'Σκούρο'),
                            ])
                              ChoiceChip(
                                label: Text(label),
                                selected: mode == settings.theme,
                                onSelected: controller == null
                                    ? null
                                    : (_) => controller.setTheme(mode),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _SettingsSection(
                    title: 'Ήχος και δόνηση',
                    children: [
                      SwitchListTile(
                        key: const Key('settings-sound'),
                        title: const Text('Ηχητικά εφέ'),
                        value: settings.sound,
                        onChanged: controller?.setSound,
                      ),
                      SwitchListTile(
                        key: const Key('settings-haptic'),
                        title: const Text('Δόνηση'),
                        value: settings.haptic,
                        onChanged: controller?.setHaptic,
                      ),
                      SwitchListTile(
                        key: const Key('settings-warning'),
                        title: const Text(
                          'Δόνηση στα τελευταία 5 δευτερόλεπτα',
                        ),
                        value: settings.haptic && settings.finalVibration,
                        onChanged: settings.haptic
                            ? controller?.setFinalVibration
                            : null,
                      ),
                    ],
                  ),
                  _SettingsSection(
                    title: 'Δοκιμή εφέ',
                    children: [
                      for (final MapEntry(key: cue, value: label)
                          in _cues.entries)
                        ListTile(
                          title: Text(label),
                          trailing: IconButton(
                            tooltip: 'Δοκιμή · $label',
                            onPressed:
                                controller != null &&
                                    (settings.sound || settings.haptic)
                                ? () => playCue(context, cue)
                                : null,
                            icon: const Icon(Icons.play_arrow_rounded),
                          ),
                        ),
                    ],
                  ),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.mic_rounded),
                      title: const Text('Δοκιμή φωνής'),
                      subtitle: const Text('Smart Judge · Wordplay'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const VoiceSession(),
                        ),
                      ),
                    ),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('Πηγές και Άδειες'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CreditsPage(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        ...children,
      ],
    ),
  );
}
