import 'package:material_ui/material_ui.dart';

import 'game.dart';
import 'game_art.dart';
import 'catalog.dart';
import 'hub.dart' show GameInfo, games;

const _violet = Color(0xff6331c6);
const _lavender = Color(0xffbd9bff);
const categoryLabels = {
  'Everyday Life': 'Καθημερινότητα',
  'Food & Drinks': 'Φαγητό και ποτό',
  'Animals & Nature': 'Ζώα και φύση',
  'Sports': 'Αθλητισμός',
  'Professions': 'Επαγγέλματα',
  'Technology': 'Τεχνολογία',
  'Gaming': 'Gaming',
  'Science': 'Επιστήμη',
};

class ContentFilterControls extends StatelessWidget {
  const ContentFilterControls({
    super.key,
    required this.categories,
    required this.selected,
    required this.filters,
    required this.onCategory,
    required this.onFilters,
  });

  final Iterable<String> categories;
  final Set<String> selected;
  final ContentFilters filters;
  final void Function(String, bool) onCategory;
  final ValueChanged<ContentFilters> onFilters;

  static const _origins = {
    ContentOrigin.both: 'Και τα δύο',
    ContentOrigin.greek: 'Ελληνικό',
    ContentOrigin.international: 'Διεθνές',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Επίλεξε 3 έως 5  ·  ${selected.length} επιλεγμένες'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final name in categories)
            FilterChip(
              label: Text(categoryLabels[name] ?? name),
              selected: selected.contains(name),
              showCheckmark: false,
              labelStyle: const TextStyle(fontWeight: FontWeight.w600),
              onSelected: selected.length == 5 && !selected.contains(name)
                  ? null
                  : (value) => onCategory(name, value),
            ),
        ],
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<ContentOrigin>(
        key: const Key('content-origin'),
        isExpanded: true,
        initialValue: filters.origin,
        decoration: const InputDecoration(labelText: 'Προέλευση'),
        items: [
          for (final entry in _origins.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) =>
            onFilters(ContentFilters(origin: value!, period: filters.period)),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<ContentPeriod>(
        key: const Key('content-period'),
        isExpanded: true,
        initialValue: filters.period,
        decoration: const InputDecoration(labelText: 'Περίοδος'),
        items: [
          for (final period in ContentPeriod.values)
            DropdownMenuItem(
              value: period,
              child: Text(period.label, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) =>
            onFilters(ContentFilters(origin: filters.origin, period: value!)),
      ),
      const SizedBox(height: 8),
      Text(
        'Οι δεκαετίες φιλτράρουν τα σενάρια Rapid Quiz και Rank It '
        'και τις έρευνες του Popular Answer. Επίλεξε Mixed για όλες τις περιόδους.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class Lobby extends StatefulWidget {
  const Lobby({
    super.key,
    required this.deck,
    this.onStart,
    this.onFilteredStart,
    this.info,
    this.catalog,
  }) : assert((info == null) == (catalog == null)),
       assert((onStart == null) != (onFilteredStart == null));
  final GameInfo? info;
  final Catalog? catalog;
  final Deck deck;
  final void Function(
    Set<String> categories,
    String profile,
    List<String> teams,
    List<List<String>> players,
  )?
  onStart;
  final void Function(
    Set<String> categories,
    String profile,
    List<String> teams,
    List<List<String>> players,
    ContentFilters filters,
  )?
  onFilteredStart;

  @override
  State<Lobby> createState() => _LobbyState();
}

class _LobbyState extends State<Lobby> {
  int page = 0;
  int get firstPage => widget.info == null ? 0 : 1;
  String profile = 'Standard';
  final selected = <String>{};
  ContentFilters filters = const ContentFilters();
  final teams = ['Αστέρια', 'Κεραυνοί'];
  final players = [
    ['Παίκτης Α1', 'Παίκτης Α2'],
    ['Παίκτης Β1', 'Παίκτης Β2'],
  ];

  @override
  void initState() {
    super.initState();
    page = firstPage;
    if (widget.info != null) {
      selected.addAll(catalogCategories);
      return;
    }
    final names = widget.deck.categories;
    selected.addAll(
      [
        'Everyday Life',
        'Food & Drinks',
        'Sports',
        ...names,
      ].where(names.contains).toSet().take(3),
    );
  }

  String get setupBlockReason {
    if (selected.length < 3) return 'Επίλεξε τουλάχιστον 3 κατηγορίες.';
    if (widget.info?.title != 'Popular Answer')
      return 'Δεν υπάρχουν αρκετές κάρτες με αυτά τα φίλτρα.';
    final count = widget.catalog!.count(
      'Popular Answer',
      profile,
      categories: selected,
      filters: filters,
    );
    for (final category in catalogCategoryOptions) {
      if (selected.contains(category)) continue;
      for (final removed in selected.length == 5 ? selected : <String?>[null]) {
        final options = {...selected, category}..remove(removed);
        if (widget.catalog!.ready(
          'Popular Answer',
          profile,
          categories: options,
          filters: filters,
        )) {
          final name = categoryLabels[category] ?? category;
          return removed == null
              ? '$count/4 πίνακες. Πρόσθεσε: $name.'
              : '$count/4 πίνακες. Αντικατάστησε «${categoryLabels[removed] ?? removed}» με «$name».';
        }
      }
    }
    return '$count/4 πίνακες. $popularAnswerFilterHint';
  }

  bool get enough =>
      selected.length >= 3 &&
      (widget.catalog?.ready(
            widget.info!.title,
            profile,
            categories: selected,
            filters: filters,
          ) ??
          (widget.deck.available(selected, filters: filters) >= 36));
  int get freshCount =>
      widget.catalog?.fresh(
        widget.info!.title,
        profile,
        categories: selected,
        filters: filters,
      ) ??
      widget.deck.fresh(selected, filters: filters);
  bool get needsRepeats =>
      !(widget.catalog?.ready(
            widget.info!.title,
            profile,
            categories: selected,
            filters: filters,
            freshOnly: true,
          ) ??
          (freshCount >= 36));

  bool valid(List<String> labels) {
    final values = labels.map((x) => x.trim().toLowerCase()).toSet();
    return !values.contains('') && values.length == labels.length;
  }

  bool get validNames => valid(teams) && players.every(valid);

  void go(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => page = index);
  }

  Future<void> confirmCategories() async {
    final fresh = freshCount;
    if (needsRepeats) {
      final accept = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Πιθανές επαναλήψεις'),
          content: Text(
            widget.info != null
                ? 'Νέες κάρτες: $fresh. Για να ολοκληρωθεί η παρτίδα μπορεί να χρειαστούν παλιότερες κάρτες.'
                : 'Νέες κάρτες: $fresh από τις 36 που προτείνουμε. Όταν εξαντληθούν θα επιστρέψουν πρώτα οι παλιότερες.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(widget.info == null ? 'Αλλαγή κατηγοριών' : 'Πίσω'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Αποδοχή'),
            ),
          ],
        ),
      );
      if (!mounted || accept != true) return;
    }
    go(2);
  }

  void start() {
    FocusManager.instance.primaryFocus?.unfocus();
    final categories = {...selected};
    final teamNames = [for (final team in teams) team.trim()];
    final rosters = [
      for (final group in players) [for (final player in group) player.trim()],
    ];
    widget.onStart?.call(categories, profile, teamNames, rosters);
    widget.onFilteredStart?.call(
      categories,
      profile,
      teamNames,
      rosters,
      filters,
    );
  }

  void rules() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading('Πώς παίζεται'),
            const SizedBox(height: 12),
            if (widget.info != null)
              Text(
                widget.info!.rules,
                style: const TextStyle(height: 1.45, fontSize: 16),
              )
            else
              const Text(
                'Δύο ομάδες, δύο προσπάθειες για καθεμία. Σε κάθε προσπάθεια ένας περιγράφει και οι υπόλοιποι μαντεύουν για 60″. Ένας αντίπαλος βλέπει την κάρτα μαζί με τον παίκτη και κρίνει.\n\n'
                'Απαγορεύονται η λέξη, οι όροι της κάρτας, κλίσεις, παράγωγα και σύνθετα με την ίδια σημασία. Χωρίς κινήσεις, συλλαβές, αρχικά ή μετάφραση. Μπορείς να πεις συνώνυμα που επιτρέπονται.\n\n'
                'Easy · 3 όροι · 1 πόντος\nMedium · 5 όροι · 2 πόντοι\nHard · 7 όροι · 3 πόντοι\n\n'
                'Η παράβαση ακυρώνει μόνο την κάρτα. Τα δύο πρώτα πάσο κάθε προσπάθειας είναι δωρεάν. Κάθε επόμενο κοστίζει 3″. Νικά η ομάδα με τους περισσότερους πόντους.',
                style: TextStyle(height: 1.45, fontSize: 16),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Κατάλαβα'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget heading(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 27,
      height: 1.12,
      letterSpacing: -.7,
      fontWeight: FontWeight.w800,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      key: Key(['new-game', 'continue', 'play'][page]),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: _violet,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 17,
        ),
      ),
      onPressed: switch (page) {
        0 => () => go(1),
        1 => enough ? confirmCategories : null,
        _ => validNames ? start : null,
      },
      child: Text(
        ['Νέα παρτίδα', 'Συνέχεια', 'Έναρξη παρτίδας'][page],
        textAlign: TextAlign.center,
      ),
    );
    return PopScope(
      canPop: page == firstPage,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && page > firstPage) go(page - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (page > firstPage || Navigator.canPop(context))
                          IconButton(
                            icon: const Icon(Icons.arrow_back_ios_new_rounded),
                            tooltip: 'Πίσω',
                            onPressed: () {
                              if (page > firstPage) {
                                go(page - 1);
                              } else {
                                Navigator.pop(context);
                              }
                            },
                          ),
                        Expanded(
                          child: Text(
                            page == 1
                                ? 'Επιλογές'
                                : page == 2
                                ? 'Ομάδες'
                                : 'Party Battle',
                            style: const TextStyle(
                              fontSize: 23,
                              letterSpacing: -1,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (page != 0) Text('$page / 2'),
                      ],
                    ),
                    if (page != 0) SetupProgress(step: page, total: 2),
                    const SizedBox(height: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        key: ValueKey(page),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: switch (page) {
                            0 => intro(),
                            1 => setup(),
                            _ => roster(),
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (page == 1 && !enough)
                      Text(
                        setupBlockReason,
                        key: const Key("setup-block-reason"),
                      ),
                    button,
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> intro() => [
    SetupHero(
      title: 'Wordplay',
      subtitle: 'Βρες τη λέξη πριν τελειώσει ο χρόνος!',
      art: SetupGameBadge(game: games.first),
    ),
    const SizedBox(height: 24),
    heading('Μία συσκευή'),
    const SizedBox(height: 8),
    const Text(
      '2 ομάδες  ·  4–12 παίκτες  ·  60″ ανά σειρά',
      style: TextStyle(fontSize: 16),
    ),
    const SizedBox(height: 8),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: rules,
        icon: const Icon(Icons.help_outline_rounded),
        label: const Text('Πώς παίζεται'),
      ),
    ),
  ];

  List<Widget> setup() {
    final count =
        widget.catalog?.count(
          widget.info!.title,
          profile,
          categories: selected,
          filters: filters,
        ) ??
        widget.deck.available(selected, filters: filters);
    final fresh = freshCount;
    return [
      if (widget.info != null) ...[
        SetupHero(
          title: widget.info!.title,
          subtitle: widget.info!.subtitle,
          art: SetupGameBadge(game: widget.info!),
        ),
        TextButton(onPressed: rules, child: const Text('Πώς παίζεται')),
      ],
      heading('Προφίλ παιχνιδιού'),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        children: [
          for (final p in catalogProfiles)
            ChoiceChip(
              label: Text(p),
              selected: profile == p,
              onSelected: (_) => setState(() => profile = p),
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (widget.info == null)
        Text(switch (profile) {
          'Casual' => 'Πιο χαλαροί περιορισμοί στην περιγραφή.',
          'Standard' => 'Ισορροπημένοι περιορισμοί στην περιγραφή.',
          _ => 'Οι πιο χρήσιμες λέξεις απαγορεύονται.',
        }),
      const SizedBox(height: 28),
      heading('Κατηγορίες'),
      const SizedBox(height: 6),
      ContentFilterControls(
        categories: widget.info == null
            ? widget.deck.categories
            : catalogCategoryOptions,
        selected: selected,
        filters: filters,
        onCategory: (name, value) => setState(() {
          if (value) {
            selected.add(name);
          } else {
            selected.remove(name);
          }
        }),
        onFilters: (value) => setState(() => filters = value),
      ),
      const SizedBox(height: 18),
      Text(
        '$count κάρτες  ·  $fresh νέες',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      if (widget.info != null) ...[
        if (enough && needsRepeats)
          const Text('Ενδέχεται να επαναληφθούν κάρτες.'),
      ] else ...[
        if (!enough)
          const Text(
            'Χρειάζονται τουλάχιστον 36 κάρτες με αυτές τις επιλογές.',
          ),
        if (enough && fresh < 36)
          const Text(
            'Λιγότερες από 36 νέες κάρτες. Άλλαξε κατηγορίες για να βρεις περισσότερες.',
          ),
        if (enough && fresh >= 36)
          const Text(
            'Όταν τελειώσουν οι νέες κάρτες, επιστρέφουν πρώτα οι παλιότερες.',
          ),
      ],
    ];
  }

  List<Widget> roster() => [
    heading('Οι ομάδες σας'),
    const SizedBox(height: 8),
    Text(
      widget.info == null
          ? '$profile  ·  2 προσπάθειες ανά ομάδα\n2–6 παίκτες ανά ομάδα'
          : '$profile  ·  2–6 παίκτες ανά ομάδα',
    ),
    for (int i = 0; i < 2; i++) ...[
      const SizedBox(height: 20),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextFormField(
                key: Key('team-$i'),
                initialValue: teams[i],
                maxLength: 22,
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    i == 0 ? Icons.star_rounded : Icons.bolt_rounded,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? _lavender
                        : _violet,
                  ),
                  labelText: i == 0 ? 'Ομάδα Α' : 'Ομάδα Β',
                  counterText: '',
                ),
                onChanged: (value) => setState(() => teams[i] = value),
              ),
              for (int j = 0; j < players[i].length; j++)
                TextFormField(
                  key: Key('player-$i-$j'),
                  initialValue: players[i][j],
                  maxLength: 22,
                  decoration: InputDecoration(
                    labelText: 'Παίκτης ${j + 1}',
                    counterText: '',
                  ),
                  onChanged: (value) => setState(() => players[i][j] = value),
                ),
              const SizedBox(height: 8),
              Wrap(
                children: [
                  TextButton.icon(
                    key: Key('add-$i'),
                    icon: const Icon(Icons.add),
                    label: const Text('Παίκτης'),
                    onPressed: players[i].length >= 6
                        ? null
                        : () => setState(() {
                            final letter = i == 0 ? 'Α' : 'Β';
                            players[i].add(
                              'Παίκτης $letter${players[i].length + 1}',
                            );
                          }),
                  ),
                  IconButton(
                    tooltip: 'Αφαίρεση τελευταίου παίκτη',
                    icon: const Icon(Icons.remove),
                    onPressed: players[i].length <= 2
                        ? null
                        : () => setState(() {
                            players[i].removeLast();
                          }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
    if (!validNames)
      const Text(
        'Συμπλήρωσε διαφορετικά ονόματα ομάδων και μοναδικά ονόματα μέσα σε κάθε ομάδα.',
      ),
    TextButton(onPressed: rules, child: const Text('Πώς παίζεται')),
  ];
}

class SetupGameBadge extends StatelessWidget {
  const SetupGameBadge({super.key, required this.game});

  final GameInfo game;

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      color: game.color,
      borderRadius: BorderRadius.circular(16),
    ),
    alignment: Alignment.center,
    child: GameGlyph(game.title),
  );
}

class SetupProgress extends StatelessWidget {
  const SetupProgress({super.key, required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: step / total,
        minHeight: 4,
        semanticsLabel: 'Βήμα $step από $total',
      ),
    ),
  );
}

class SetupHero extends StatelessWidget {
  const SetupHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.art,
  });

  final String title;
  final String subtitle;
  final Widget art;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff7543e3), Color(0xff49219e)],
        ),
      ),
      child: CustomPaint(
        painter: const _HeroCurves(),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final copy = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      height: 1.15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(subtitle, style: const TextStyle(color: Colors.white)),
                ],
              );
              final effectiveWidth =
                  constraints.maxWidth /
                  MediaQuery.textScalerOf(context).scale(1);
              if (effectiveWidth < 300) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [art, const SizedBox(height: 8), copy],
                );
              }
              return Row(
                children: [
                  Expanded(child: copy),
                  const SizedBox(width: 16),
                  art,
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _HeroCurves extends CustomPainter {
  const _HeroCurves();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = const Color(0x24ffffff)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final center = Offset(size.width, 0);
    for (final radius in [64.0, 94.0, 124.0]) {
      canvas.drawCircle(center, radius, ink);
    }
  }

  @override
  bool shouldRepaint(_HeroCurves oldDelegate) => false;
}
