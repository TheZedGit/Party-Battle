import 'dart:async';
import 'dart:math';
import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'listener.dart';
import 'metrics.dart';

// Each speaker repeats a balanced block with the room conditions reversed.
// Alternate which room goes first to reduce practice effects.
const _pairs = [
  ('ρόδα', 'ρόδες', 'ρόδι'),
  ('σκύλος', 'σκυλάκι', 'σκηνή'),
  ('νερό', 'νεροχύτη', 'νεύρο'),
  ('σέλα', 'σέλα', 'σέλας'),
  ('σπίτι', 'σπίτια', 'σπίθα'),
  ('φούρνος', 'φούρνοι', 'φρούτο'),
  ('πόδι', 'ποδαράκι', 'πόλη'),
  ('βουνό', 'βουνοκορφή', 'βούτυρο'),
  ('ήλιος', 'ήλιος', 'ήχος'),
  ('κάμερα', 'κάμερες', 'κάμαρα'),
  ('γράμμα', 'γράμματα', 'γραμμάρια'),
  ('ψάρι', 'ψαράκι', 'ψαλίδι'),
  ('γάλα', 'ρυζόγαλο', 'γάτα'),
  ('ηχώ', 'ηχώ', 'ήχους'),
  ('παιδί', 'παιδιά', 'πεδίο'),
  ('μήνυμα', 'μηνύματα', 'μνήμα'),
  ('αστέρι', 'αστεράκι', 'αστείο'),
  ('πατάτα', 'πατατοσαλάτα', 'πάτωμα'),
  ('πέτρα', 'πέτρα', 'πέταλο'),
  ('ποδήλατο', 'ποδήλατα', 'ποδιά'),
  ('άνθρωπος', 'ανθρώπους', 'άνθος'),
  ('βροχή', 'βροχερός', 'βιαστικός'),
  ('δέντρο', 'δεντρόσπιτο', 'δέρμα'),
  ('σκάλα', 'σκάλα', 'δασκάλα'),
  ('λουλούδι', 'λουλούδια', 'λουκούμια'),
  ('κουζίνα', 'κουζίνες', 'καμπίνες'),
  ('θέατρο', 'θεατρική', 'θέα'),
  ('πόρτα', 'εξώπορτα', 'πορτοκάλι'),
  ('μέλι', 'μέλι', 'μέλη'),
  ('παίζω', 'παίξαμε', 'πιάσαμε'),
  ('κήπος', 'κήπους', 'κύκλους'),
  ('σοκολάτα', 'σοκολατάκι', 'σαλάτα'),
  ('χιόνι', 'χιονοπόλεμο', 'χυμό'),
  ('χέρι', 'χέρι', 'χαίρε'),
  ('βιβλίο', 'βιβλία', 'βίδες'),
  ('μπάλα', 'μπάλες', 'μπάρες'),
  ('μουσική', 'μουσικό', 'μουσακά'),
  ('ψωμί', 'σκορδόψωμο', 'ψώνια'),
  ('λεμόνι', 'λεμόνι', 'λιμάνι'),
  ('δρόμος', 'δρόμους', 'τρόπους'),
  ('γάλα', 'γάλακτος', 'γαλάζιο'),
  ('φάρμακο', 'φαρμακείο', 'φόρεμα'),
  ('άμμος', 'αμμόκαστρο', 'άνεμο'),
  ('μήλο', 'μήλο', 'μύλο'),
  ('κουρτίνα', 'κουρτίνες', 'κουβέρτες'),
  ('σκύλος', 'σκύλους', 'στύλους'),
  ('μαθητής', 'μαθητική', 'μαθηματικά'),
  ('πάγος', 'παγοθήκη', 'πάγκο'),
  ('θάλασσα', 'θάλασσα', 'θαλασσοπούλι'),
  ('ρόδα', 'ροδάκι', 'ροδάκινο'),
];
const _promptPrefix = 'Είπα ';

({String text, String term, bool forbidden, int speaker, bool noisy}) promptAt(
  int i,
) {
  final person = i ~/ 20, slot = i % 10;
  final pair = _pairs[person * 5 + slot % 5];
  final forbidden = (slot + person).isEven;
  return (
    text: '$_promptPrefix${forbidden ? pair.$2 : pair.$3}.',
    term: pair.$1,
    forbidden: forbidden,
    speaker: person + 1,
    noisy: (i % 20 >= 10) != person.isOdd,
  );
}

class VoiceSession extends StatefulWidget {
  const VoiceSession({super.key});
  @override
  State<VoiceSession> createState() => _VoiceSessionState();
}

enum _Phase { idle, starting, listening, waiting }

class _VoiceSessionState extends State<VoiceSession>
    with WidgetsBindingObserver {
  final _listener = VoiceListener();
  final _clock = clock.stopwatch();
  final _rows = <Trial>[];
  Timer? _timer;
  int? _hit, _mark;
  int _level = 0;
  Completer<void>? _resume;
  int _generation = 0;
  var _phase = _Phase.idle;
  String _message = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _timer?.cancel();
    _resume?.complete();
    _listener.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume?.complete();
      _resume = null;
    }
    if ((state == AppLifecycleState.inactive && _phase != _Phase.starting) ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_phase != _Phase.idle)
        _cancel('Η προσπάθεια διακόπηκε. Επανάλαβε τη φράση.');
    }
  }

  void _cancel(String reason) {
    _generation++;
    _timer?.cancel();
    _resume?.complete();
    _resume = null;
    unawaited(_listener.stop());
    setState(() {
      _phase = _Phase.idle;
      _message = reason;
    });
  }

  Future<void> _start() async {
    final attemptNumber = ++_generation;
    _level = 0;
    _hit = _mark = null;
    _clock
      ..reset()
      ..start();
    setState(() {
      _phase = _Phase.starting;
      _message = '';
    });
    // Never spend the recording interval on a system prompt or a cold model load.
    _timer = Timer(const Duration(seconds: 60), _finish);
    final allowed = await _listener.permission();
    if (!mounted || attemptNumber != _generation) return;
    if (!allowed) {
      _cancel('Έλεγξε την άδεια μικροφώνου στις ρυθμίσεις της συσκευής.');
      return;
    }
    final prepared = await _listener.prepare();
    if (!mounted || attemptNumber != _generation) return;
    if (!prepared) {
      _cancel(_unavailable);
      return;
    }
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive) {
      _resume = Completer<void>();
      await _resume!.future;
      if (!mounted || attemptNumber != _generation) return;
    }
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 12), _finish);
    final prompt = promptAt(_rows.length);
    final ready = await _listener.start(
      prompt.term,
      () {
        if (attemptNumber == _generation) _hit ??= _clock.elapsedMilliseconds;
      },
      () {
        if (attemptNumber == _generation) _finish();
      },
      onSignal: (level) {
        if (mounted && attemptNumber == _generation && level > _level) {
          setState(() => _level = level);
        }
      },
      expected: prompt.text.substring(_promptPrefix.length),
    );
    if (!mounted || attemptNumber != _generation) return;
    if (!ready) {
      _cancel(_unavailable);
      return;
    }
    setState(() => _phase = _Phase.listening);
  }

  String get _signal => switch (_level) {
    0 => 'Δεν έχουν φτάσει δείγματα από το μικρόφωνο.',
    1 => 'Το μικρόφωνο στέλνει σιωπή ή πολύ χαμηλό ήχο.',
    _ => 'Έφτασε ήχος στο Whisper.',
  };

  static const _unavailable =
      'Η αναγνώριση Whisper εκτός σύνδεσης δεν είναι διαθέσιμη. Έλεγξε την άδεια μικροφώνου.';
  void _markEnd() {
    _mark = _clock.elapsedMilliseconds;
    setState(() => _phase = _Phase.waiting);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 6), _finish);
  }

  void _finish() {
    if (_phase == _Phase.starting) {
      _cancel(_unavailable);
      return;
    }
    if (_mark == null) {
      _cancel('Δεν σημειώθηκε τέλος. Επανάλαβε τη φράση.');
      return;
    }
    final p = promptAt(_rows.length);
    final delay = _mark == null || _hit == null ? null : max(0, _hit! - _mark!);
    final row = Trial(
      p.forbidden,
      _hit != null,
      delay,
      _listener.hasSpeech,
      hasExpectedSpeech: _listener.hasExpectedSpeech,
    );
    _rows.add(row);
    _cancel(
      !row.hasSpeech
          ? '$_signal Δεν επιστράφηκε κείμενο.'
          : row.detected == p.forbidden
          ? 'Σωστή εκτίμηση.'
          : row.detected
          ? 'Ψευδής συναγερμός.'
          : 'Χαμένη παράβαση.',
    );
  }

  Summary _summary(bool noisy) => Summary([
    for (int i = 0; i < _rows.length; i++)
      if (promptAt(i).noisy == noisy) _rows[i],
  ]);
  Widget _report(String title, Summary s) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Text(
        '$title · ${s.passes ? "Εντός στόχων" : "Εκτός στόχων ή ελλιπή στοιχεία"}\nΕντοπισμοί ${s.tp}/50 · Ψευδείς συναγερμοί ${s.fp}/50\nΧωρίς κείμενο ${s.silent} · p95 ≈ ${s.p95 == null ? "—" : "${s.p95} ms"}'
        '\nΧαμένες παραβάσεις ${s.fn}\n'
        'Χωρίς κείμενο ${s.missedWithoutSpeech} · Λείπει η ζητούμενη λέξη ${s.missedWithoutExpectedSpeech} · Αστοχία κριτή ${s.missedWithExpectedSpeech}',
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final n = _rows.length;
    final p = n < 200 ? promptAt(n) : null;
    final style = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Δοκιμή φωνής')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Wordplay · $n/200', style: style.titleMedium),
              LinearProgressIndicator(value: n / 200),
              const SizedBox(height: 16),
              if (p != null) ...[
                Text(
                  'Ομιλητής ${p.speaker}/10 · ${p.noisy ? "Θόρυβος παρέας" : "Ησυχία"}',
                  style: style.titleLarge,
                ),
                if (n % 10 == 0)
                  Text(
                    p.noisy
                        ? 'Η παρέα συζητά σε σταθερή ένταση, με συναίνεση όλων.'
                        : 'Ζητήστε ησυχία από την παρέα.',
                  ),
                const SizedBox(height: 16),
                Text(p.text, style: style.headlineMedium),
                const SizedBox(height: 12),
                Text(switch (_phase) {
                  _Phase.idle => _message,
                  _Phase.starting => 'Περίμενε…',
                  _Phase.listening =>
                    'Μίλησε τώρα και πάτησε μόλις τελειώσεις.',
                  _Phase.waiting =>
                    'Μικρόφωνο ενεργό · αναμονή έως 6 δευτερόλεπτα…',
                }),
                const SizedBox(height: 12),
                if (_phase == _Phase.listening || _phase == _Phase.waiting)
                  Text(_signal),
                if (_phase == _Phase.idle)
                  FilledButton(
                    onPressed: _start,
                    child: const Text('Έναρξη μικροφώνου'),
                  )
                else if (_phase == _Phase.listening)
                  FilledButton(
                    onPressed: _markEnd,
                    child: const Text('Τέλος φράσης'),
                  ),
                if (_phase != _Phase.idle)
                  TextButton(
                    onPressed: () => _cancel('Διακοπή.'),
                    child: const Text('Διακοπή'),
                  ),
                const SizedBox(height: 18),
                const Text(
                  '10 διαφορετικές φωνές με ποικιλία προφορών. Κάθε άτομο διαβάζει 10 φράσεις δύο φορές στην ίδια απόσταση. Μίλησε μόνο όταν δοθεί σήμα. Κάνε μια σύντομη παύση στο τέλος της φράσης για να ολοκληρωθεί η αναγνώριση. Το μικρόφωνο κλείνει αυτόματα.',
                ),
              ] else ...[
                _report('Ησυχία', _summary(false)),
                _report('Παρέα', _summary(true)),
                const Text(
                  'Το p95 μετρά από το πάτημα έως την πρώτη αντιστοίχιση. Προγενέστερη αντιστοίχιση μετρά ως 0 ms. Πρόκειται για εκτίμηση.',
                ),
                for (int i = 0; i < 10; i++) _speaker(i),
              ],
              const SizedBox(height: 14),
              const Text(
                'Η δοκιμή χρησιμοποιεί το ενσωματωμένο Whisper εκτός σύνδεσης, χωρίς αποθήκευση ήχου ή μεταγραφών. Τα αποτελέσματα χάνονται όταν φύγεις.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _speaker(int i) {
    final s = Summary(_rows.skip(i * 20).take(20));
    return Text(
      'Ομιλητής ${i + 1} · Εντοπισμοί ${s.tp}/10 · Ψευδείς ${s.fp}/10 · Χωρίς κείμενο ${s.silent}',
    );
  }
}
