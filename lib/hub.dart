import 'package:material_ui/material_ui.dart';

import 'actions.dart';
import 'credits.dart';
import 'lan/bridge.dart';
import 'lan/screens.dart';
import 'quiz.dart';
import 'session.dart';
import 'settings.dart';
import 'tournament.dart';
import 'words.dart';

class GameInfo {
  const GameInfo(this.title, this.subtitle, this.rules, this.icon, this.color);

  final String title;
  final String subtitle;
  final String rules;
  final IconData icon;
  final Color color;
}

const games = [
  GameInfo(
    'Wordplay',
    'Περιέγραψε τη λέξη με περιορισμούς.',
    '',
    Icons.chat_bubble_outline,
    Color(0xffbd9bff),
  ),
  GameInfo(
    'Rapid Quiz',
    'Γρήγορες ερωτήσεις και κοινό buzzer.',
    'Δύο σειρές ανά ομάδα με τρεις ερωτήσεις η καθεμία. Ο κριτής διαβάζει και μετά ξεκινά τα 10″. Σωστή απάντηση ανεβάζει επίπεδο και δίνει 1, 2 ή 3 πόντους. Λάθος ή πάσο επαναφέρει το Easy. Στο τέλος τρεις κοινές ερωτήσεις με 10″ για buzzer και 5″ για απάντηση.',
    Icons.bolt_rounded,
    Color(0xffffca58),
  ),
  GameInfo(
    'Head Guess',
    'Μάντεψε τι γράφει η κάρτα στο μέτωπό σου.',
    'Δύο σειρές των 45″ ανά ομάδα. Βάλε την οθόνη προς την ομάδα. Οι συμπαίκτες περιγράφουν χωρίς στόχο, παράγωγα, ορθογραφία ή μετάφραση. Ο συμπαίκτης καταγράφει σωστό (+1), πάσο ή παράβαση (0).',
    Icons.badge_outlined,
    Color(0xff71d6fa),
  ),
  GameInfo(
    'Ten Seconds',
    'Δώσε τρεις απαντήσεις σε δέκα δευτερόλεπτα.',
    'Τέσσερις προσπάθειες ανά ομάδα. Μετά την ανάγνωση, δώστε τρεις διαφορετικές έγκυρες απαντήσεις σε 10″ για 2 πόντους. Αν αποτύχετε και η αντίπαλη ομάδα ήταν πίσω στην αρχή της σειράς, έχει 5″ για μία νέα απάντηση και 1 πόντο.',
    Icons.timer_outlined,
    Color(0xffff9277),
  ),
  GameInfo(
    'Charades',
    'Κάνε παντομίμα, με ή χωρίς ανατροπή.',
    'Τρεις σειρές των 45″ ανά ομάδα. Χρησιμοποίησε μόνο κινήσεις. Η σωστή μαντεψιά δίνει 2 πόντους. Στο Plot Twist αποκαλύπτεται δεύτερη πράξη στα 15″ και πρέπει να βρεθούν και οι δύο. Στο Modifier εκτέλεσε την πράξη με τον τρόπο της κάρτας. Υπάρχει καθιστή εκτέλεση.',
    Icons.pan_tool_outlined,
    Color(0xffff9bcd),
  ),
  GameInfo(
    'Word Rush',
    'Πες μια έγκυρη λέξη πριν λήξουν τα 5″.',
    'Τέσσερις μονομαχίες με έναν παίκτη ανά ομάδα. Καθένας έχει πέντε ευκαιρίες. Παίζετε εναλλάξ με κοινό περιορισμό και 5″ για κάθε λέξη. Κάθε νέα, έγκυρη λέξη δίνει 1 πόντο. Κλίσεις και πάσο δίνουν 0.',
    Icons.swap_horiz_rounded,
    Color(0xff66e5c2),
  ),
  GameInfo(
    'Popular Answer',
    'Βρες τις δημοφιλέστερες απαντήσεις.',
    'Βρείτε τις πέντε πιο δημοφιλείς απαντήσεις μέσα σε 10″ ανά υποβολή. Στο πρώτο λάθος, επανάληψη ή λήξη, η άλλη ομάδα έχει μία ευκαιρία να ανοίξει κρυφή θέση.',
    Icons.bar_chart_rounded,
    Color(0xffa6db76),
  ),
  GameInfo(
    'Rank It',
    'Βάλε τα στοιχεία στη σωστή σειρά.',
    'Τέσσερις σειρές ανά ομάδα, από Easy έως Expert. Έχεις 30″ για να βάλεις τα στοιχεία στη σειρά με τα βέλη. Μόνο η πλήρως σωστή κατάταξη κερδίζει 1 έως 4 πόντους.',
    Icons.stacked_bar_chart_rounded,
    Color(0xff91adff),
  ),
];

class GameGallery extends StatelessWidget {
  const GameGallery({
    super.key,
    required this.available,
    required this.select,
    required this.tournament,
  });

  final bool Function(String) available;
  final void Function(BuildContext, GameInfo) select;
  final void Function(BuildContext) tournament;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: const LinearGradient(
                        colors: [Color(0xff6331c6), Color(0xff45168e)],
                      ),
                    ),
                    child: Stack(
                      children: [
                        const Padding(
                          padding: EdgeInsetsDirectional.only(end: 48),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Party Battle',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 36,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1.6,
                                ),
                              ),
                              Text(
                                'Διάλεξε παιχνίδι για την παρέα',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PositionedDirectional(
                          top: 0,
                          end: 0,
                          child: IconButton(
                            tooltip: 'Ρυθμίσεις',
                            style: IconButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsPage(),
                              ),
                            ),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const LanMenu(),
                  FilledButton.icon(
                    key: const Key('tournament'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xff6331c6),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => tournament(context),
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('Tournament'),
                  ),
                  const SizedBox(height: 12),
                  for (final game in games)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: theme.brightness == Brightness.dark
                            ? const Color(0xff241e36)
                            : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(color: game.color, width: 1.2),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key(game.title),
                          onTap: available(game.title)
                              ? () => select(context, game)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(9),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: game.color,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: Icon(
                                    game.icon,
                                    color: const Color(0xff241e36),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        game.title,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      Text(
                                        game.subtitle,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  available(game.title)
                                      ? Icons.chevron_right_rounded
                                      : Icons.lock_outline,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  TextButton(
                    key: const Key('credits'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CreditsPage(),
                      ),
                    ),
                    child: const Text('Πηγές και Άδειες'),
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

class SessionTable extends StatefulWidget {
  const SessionTable({super.key, required this.session});

  final Session session;

  static void pauseOf(BuildContext context) {
    final state = context.findAncestorStateOfType<_SessionTableState>();
    state?.pause();
  }

  @override
  State<SessionTable> createState() => _SessionTableState();
}

class _SessionTableState extends State<SessionTable>
    with WidgetsBindingObserver {
  Session get setup => widget.session;
  bool hidden = false;
  bool confirming = false;
  List<int>? scores;

  late final Session session = Session(
    game: setup.game,
    profile: setup.profile,
    teams: setup.teams,
    players: setup.players,
    cards: setup.cards,
    first: setup.first,
    seen: setup.seen,
    resume: setup.resume,
    checkpoint: setup.checkpoint,
    finish: (points) {
      if (TournamentScope.maybeOf(context) != null) {
        setup.finish(points);
      } else {
        setup.finish(points);
        setState(() => scores = List.of(points));
      }
    },
  );

  late final Widget table = switch (session.game) {
    'Rapid Quiz' || 'Rank It' => QuizGame(session: session),
    'Head Guess' || 'Charades' || 'Ten Seconds' => ActionGame(session: session),
    'Word Rush' || 'Popular Answer' => WordsGame(session: session),
    _ => throw StateError('Unknown session: ${session.game}'),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pause();
  }

  void pause() {
    if (scores == null && !hidden) setState(() => hidden = true);
  }

  Future<void> exit() async {
    if (confirming) return;
    if (scores != null) {
      Navigator.pop(context);
      return;
    }
    setState(() => confirming = true);
    final inTournament = TournamentScope.maybeOf(context) != null;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(inTournament ? 'Τέλος τουρνουά;' : 'Τέλος παρτίδας;'),
        content: Text(
          inTournament
              ? 'Η έξοδος τερματίζει ολόκληρο το τουρνουά και χάνεται η πρόοδός του.'
              : 'Το σκορ θα χαθεί.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Συνέχεια'),
          ),
          TextButton(
            key: const Key('confirm-exit'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Έξοδος'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (leave == true) {
      Navigator.pop(context);
    } else {
      setState(() => confirming = false);
    }
  }

  Widget result(List<int> points) {
    final difference = points[0] - points[1];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.emoji_events_rounded,
              size: 68,
              color: Color(0xffefac28),
            ),
            const SizedBox(height: 12),
            Text(
              difference == 0
                  ? 'Ισοπαλία!'
                  : 'Νίκη • ${session.teams[difference > 0 ? 0 : 1]}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
            ),
            for (var team = 0; team < 2; team++)
              Card(
                child: ListTile(
                  title: Text(session.teams[team]),
                  trailing: Text(
                    '${points[team]}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 24,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: exit,
              child: const Text('Επιλογή παιχνιδιού'),
            ),
          ],
        ),
      ),
    );
  }

  Widget cover(BuildContext context) => Positioned.fill(
    child: ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 12),
              const Text(
                'Σε παύση',
                style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              if (!confirming)
                FilledButton(
                  onPressed: () => setState(() => hidden = false),
                  child: const Text('Συνέχεια'),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final covered = hidden || confirming;
    return PopScope(
      canPop: scores != null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) exit();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    leading: const HostButton(),
                    title: Text(
                      session.game,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    trailing: IconButton(
                      key: const Key('leave'),
                      tooltip: 'Έξοδος από την παρτίδα',
                      onPressed: exit,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  Expanded(
                    child: scores != null
                        ? LanFrame(
                            game: session.game,
                            phase: 'result',
                            teams: session.teams,
                            scores: scores!,
                            child: result(scores!),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              TickerMode(
                                enabled: !covered,
                                child: ExcludeSemantics(
                                  excluding: covered,
                                  child: IgnorePointer(
                                    ignoring: covered,
                                    child: table,
                                  ),
                                ),
                              ),
                              if (covered) cover(context),
                            ],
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
