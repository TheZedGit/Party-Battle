import 'package:material_ui/material_ui.dart';

import 'actions.dart';
import 'battle_mark.dart';
import 'game_art.dart';
import 'credits.dart';
import 'lan/bridge.dart';
import 'lan/screens.dart';
import 'quiz.dart';
import 'round_ui.dart';
import 'session.dart';
import 'round_rules.dart';
import 'settings.dart';
import 'tournament.dart';
import 'words.dart';

class GameInfo {
  const GameInfo(this.title, this.subtitle, this.rules, this.color);

  final String title;
  final String subtitle;
  final String rules;

  final Color color;
}

const games = [
  GameInfo(
    'Wordplay',
    'Περιέγραψε τη λέξη με περιορισμούς.',
    'Ο περιγραφέας και ο αντίπαλος κριτής κοιτάζουν την κάρτα. Οι συμπαίκτες μαντεύουν. Κάθε ομάδα παίζει δύο σειρές των 60″.\n\n'
        'Πριν την έναρξη διάλεξε Easy, Medium ή Hard. Κάθε σωστή απάντηση δίνει αντίστοιχα 1, 2 ή 3 πόντους και η κάρτα έχει 3, 5 ή 7 απαγορεύσεις.\n\n'
        'Μην πεις τον στόχο, απαγορευμένους όρους, κλίσεις, παράγωγα ή σύνθετα με την ίδια σημασία. Χωρίς κινήσεις, συλλαβές, αρχικά ή μετάφραση. Η παράβαση ακυρώνει μόνο την κάρτα. Από το τρίτο πάσο της σειράς χάνεις 3″ κάθε φορά.',
    Color(0xffbd9bff),
  ),
  GameInfo(
    'Rapid Quiz',
    'Γρήγορες ερωτήσεις και κοινό buzzer.',
    'Rapid Fire • Δύο σειρές ανά ομάδα, με τρεις ερωτήσεις η καθεμία. Ο αντίπαλος κριτής κρατά το κινητό, διαβάζει και ξεκινά τα 10″. Η ενεργή ομάδα δίνει μία προφορική απάντηση.\n\n'
        'Ο κριτής πατά «Απάντησαν» και μετά σωστό ή λάθος. Η απόφαση κλειδώνει μόνη της σε 3″, εκτός αν πατήσει «Αλλαγή απόφασης». Από συνδεδεμένο κινητό ο κριτής πατά «Κλείδωμα». Η επόμενη ερώτηση της ίδιας σειράς ανοίγει αμέσως. Σωστή απάντηση ανεβάζει επίπεδο και δίνει 1, 2 ή 3 πόντους. Λάθος ή πάσο επαναφέρει το Easy.\n\n'
        'Fastest Finger • Στις τρεις κοινές ερωτήσεις δηλώνουν ετοιμότητα και οι δύο ομάδες. Έχουν 10″ για να πατήσουν buzzer. Η ομάδα που προλαβαίνει έχει 5″ για μία απάντηση και μπορεί να κερδίσει 2 πόντους. Η απόφαση κλειδώνει όπως στο Rapid Fire.',

    Color(0xffffca58),
  ),
  GameInfo(
    'Head Guess',
    'Ρώτα και βρες τι είσαι. Η ομάδα απαντά μόνο ναι ή όχι.',
    'Δύο σειρές των 90″ ανά ομάδα. Βάλε την οθόνη προς την ομάδα και κάνε ερωτήσεις. Οι συμπαίκτες λένε την κατηγορία και μετά απαντούν μόνο Ναι, Όχι ή Δεν ξέρω. Κάθε κάρτα που βρίσκεις αξίζει +2. Μία φορά σε κάθε κάρτα η ομάδα μπορεί να πει μία λέξη για βοήθεια, και τότε αξίζει +1. Αν κάποιος περιγράψει, είναι παράβαση (0).',

    Color(0xff71d6fa),
  ),
  GameInfo(
    'Ten Seconds',
    'Δώσε τρεις απαντήσεις σε δέκα δευτερόλεπτα.',
    'Τέσσερις προσπάθειες ανά ομάδα. Μετά την ανάγνωση, δώστε τρεις διαφορετικές έγκυρες απαντήσεις σε 10″ για 2 πόντους. Αν αποτύχετε και η αντίπαλη ομάδα ήταν πίσω στην αρχή της σειράς, έχει $reboundSeconds″ για μία νέα απάντηση και 1 πόντο.',

    Color(0xffff9277),
  ),
  GameInfo(
    'Charades',
    'Κάνε παντομίμα, με ή χωρίς ανατροπή.',
    'Τρεις σειρές των 45″ ανά ομάδα. Χρησιμοποίησε μόνο κινήσεις. Η σωστή μαντεψιά δίνει 2 πόντους. Στο Plot Twist αποκαλύπτεται δεύτερη πράξη στα 15″ και πρέπει να βρεθούν και οι δύο. Στο Modifier εκτέλεσε την πράξη με τον τρόπο της κάρτας. Υπάρχει καθιστή εκτέλεση.',

    Color(0xffff9bcd),
  ),
  GameInfo(
    'Word Rush',
    'Πες μια έγκυρη λέξη πριν λήξουν τα $wordRushSeconds″.',
    'Τέσσερις μονομαχίες με έναν παίκτη ανά ομάδα. Καθένας έχει πέντε ευκαιρίες. Παίζετε εναλλάξ με κοινό περιορισμό και $wordRushSeconds″ για κάθε λέξη. Κάθε νέα, έγκυρη λέξη δίνει 1 πόντο. Κλίσεις και πάσο δίνουν 0.',

    Color(0xff66e5c2),
  ),
  GameInfo(
    'Popular Answer',
    'Βρες τις δημοφιλέστερες απαντήσεις.',
    'Δύο πίνακες ανά ομάδα. Βρείτε τις πέντε πιο δημοφιλείς απαντήσεις μιας έρευνας. Έχετε $popularAnswerSeconds″ ανά προφορική απάντηση. Οι θέσεις δίνουν από 5 έως 1 πόντο.\n\n'
        'Ο αντίπαλος κριτής πατά «Δόθηκε απάντηση» για να σταματήσει το ρολόι και καταχωρίζει αυτό που άκουσε. Κάθε σωστή απάντηση ανοίγει μια θέση και ξεκινά νέο χρόνο.\n\n'
        'Στο πρώτο λάθος, επανάληψη ή λήξη, η άλλη ομάδα έχει $popularAnswerSeconds″ και μία ευκαιρία για κρυφή θέση. Μετά ο πίνακας κλείνει.',

    Color(0xffa6db76),
  ),
  GameInfo(
    'Rank It',
    'Βάλε τα στοιχεία στη σωστή σειρά.',
    'Τέσσερις σειρές ανά ομάδα, από Easy έως Expert. Η ομάδα βλέπει όλες τις επιλογές μαζί, συζητά και τις βάζει στη σειρά με σύρσιμο ή με τα βέλη, σε 90″ έως 120″. Οι τιμές εμφανίζονται μετά την υποβολή. Μόνο ολόκληρη η σωστή σειρά δίνει 1 έως 4 πόντους.',

    Color(0xff91adff),
  ),
];

Future<void> showGameRules(
  BuildContext context, {
  GameInfo? game,
  List<GameInfo>? selection,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: FractionallySizedBox(
      heightFactor: .88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              game?.title ?? 'Πώς παίζεται',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (game case final info?)
                  Text(
                    info.rules,
                    style: const TextStyle(fontSize: 16, height: 1.45),
                  )
                else ...[
                  const Text(
                    'Φτιάξτε δύο ομάδες και ορίστε ποιος κρατά το κινητό. '
                    'Ο αντίπαλος κριτής καταγράφει ό,τι ακούστηκε πριν λήξει ο χρόνος. '
                    'Ελέγξτε τις αμφισβητήσεις πριν κλειδώσετε το σκορ.',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Διαλέξτε ένα παιχνίδι ή παίξτε 3–5 σε τουρνουά. '
                    'Κάθε νίκη δίνει 3 βαθμούς τουρνουά και κάθε ισοπαλία 1 ανά ομάδα.',
                  ),
                  const SizedBox(height: 12),
                  for (final info in selection ?? games)
                    ExpansionTile(
                      key: ValueKey(info.title),
                      title: Text(info.title),
                      subtitle: Text(info.subtitle),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.rules,
                          style: const TextStyle(fontSize: 16, height: 1.45),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Κατάλαβα'),
            ),
          ),
        ],
      ),
    ),
  ),
);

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
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: LayoutBuilder(
                builder: (context, box) {
                  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                  final columns = (box.maxWidth / (162 * scale.clamp(1.0, 2.0)))
                      .floor()
                      .clamp(1, 4);
                  final wide = box.maxWidth > 680 && scale < 1.3;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const BattleMark(size: 56),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  const TextSpan(text: 'Party '),
                                  TextSpan(
                                    text: 'Battle',
                                    style: TextStyle(
                                      color: dark
                                          ? const Color(0xffc6adff)
                                          : const Color(0xff6331c6),
                                    ),
                                  ),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: wide ? 34 : 27,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1.25,
                                height: 1.04,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          if (wide) const LanMenu(),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Ρυθμίσεις',
                            style: IconButton.styleFrom(
                              backgroundColor: theme.colorScheme.surface,
                              foregroundColor: theme.colorScheme.onSurface,
                              minimumSize: const Size.square(48),
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsPage(),
                              ),
                            ),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _TournamentBanner(onTap: () => tournament(context)),
                      if (!wide) const LanMenu(stretch: true),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => showGameRules(context),
                          icon: const Icon(Icons.help_outline_rounded),
                          label: const Text('Πώς παίζεται'),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'Παιχνίδια',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.65,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (int i = 0; i < games.length; i += columns)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (int n = 0; n < columns; n++) ...[
                                  if (n != 0) const SizedBox(width: 12),
                                  Expanded(
                                    child: i + n < games.length
                                        ? _GameTile(
                                            game: games[i + n],
                                            onTap: available(games[i + n].title)
                                                ? () => select(
                                                    context,
                                                    games[i + n],
                                                  )
                                                : null,
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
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
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TournamentBanner extends StatelessWidget {
  const _TournamentBanner({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact =
          box.maxWidth < 316 || MediaQuery.textScalerOf(context).scale(16) > 20;
      final wide = box.maxWidth >= 680;
      final size = wide
          ? 186.0
          : compact
          ? 100.0
          : (box.maxWidth * 0.39).clamp(112.0, 142.0);
      final reduce = MediaQuery.disableAnimationsOf(context);
      final art = TweenAnimationBuilder<double>(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 450),
        curve: Curves.easeOutBack,
        tween: Tween(begin: reduce ? 1.0 : 0.76, end: 1),
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: TournamentArt(size: size),
      );
      return Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: [Color(0xff49219e), Color(0xff6730cf), Color(0xff8a50ef)],
            ),
          ),
          child: InkWell(
            key: const Key('tournament'),
            onTap: onTap,
            child: Stack(
              alignment: Alignment.centerRight,
              children: [
                const Positioned.fill(
                  child: IgnorePointer(child: CustomPaint(painter: _Rays())),
                ),
                if (!compact) Positioned(right: wide ? 36 : 4, child: art),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    wide ? 32 : 18,
                    wide ? 26 : 18,
                    compact ? 16 : size + 8,
                    wide ? 26 : 18,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (compact) Center(child: art),
                      Text(
                        'Tournament',
                        style: TextStyle(
                          fontSize: wide
                              ? 40
                              : box.maxWidth < 350
                              ? 25
                              : 28,
                          color: Colors.white,
                          letterSpacing: -1.05,
                          height: 1.12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        '3–5 παιχνίδια • 2 ομάδες',
                        style: TextStyle(
                          fontSize: 15,
                          color: Color(0xffefe7ff),
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xffffd260),
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 9,
                            children: [
                              Text(
                                'Έναρξη',
                                style: TextStyle(
                                  color: Color(0xff281340),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 20,
                                color: Color(0xff281340),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Rays extends CustomPainter {
  const _Rays();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(
      size.width - (size.width >= 680 ? 128 : 74),
      size.height / 2,
    );
    final ink = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0x2bffffff), Color(0x00ffffff)],
      ).createShader(const Rect.fromLTWH(-210, -210, 420, 420));
    for (int n = 0; n < 14; n++) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(0, -230)
          ..lineTo(44, -224)
          ..close(),
        ink,
      );
      canvas.rotate(3.141592653589793 / 7);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Rays old) => false;
}

class _GameTile extends StatelessWidget {
  const _GameTile({required this.game, required this.onTap});
  final GameInfo game;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Material(
      color: Color.alphaBlend(
        game.color.withValues(alpha: dark ? 0.07 : .105),
        scheme.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: game.color.withValues(alpha: dark ? 0.45 : .74),
          width: 1.4,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key(game.title),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: game.color,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: GameGlyph(game.title),
                    ),
                  ),
                  Icon(
                    onTap == null
                        ? Icons.lock_outline
                        : Icons.arrow_forward_rounded,
                    color: scheme.onSurfaceVariant,
                    size: 21,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                game.title,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 19,
                  letterSpacing: -.55,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                onTap == null ? 'Μη διαθέσιμο' : game.subtitle,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.32,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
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
              if (!confirming) ...[
                SecretCardWarning(game: session.game),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => setState(() => hidden = false),
                  child: const Text('Συνέχεια'),
                ),
              ],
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
