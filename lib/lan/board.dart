import 'package:material_ui/material_ui.dart';

/// One option. [value] and [right] exist only once the answer is in.
class LanItem {
  const LanItem(this.label, {this.value, this.right});

  /// Stands for an answer nobody has found yet.
  static const hidden = '• • •';
  final String label;
  final String? value;
  final bool? right;
}

/// A list the team puts in order, or the places of a survey when [top] and
/// [bottom] are empty. The TV and every connected phone show it, so it must
/// never hold what the team has yet to find.
class LanBoard {
  const LanBoard({
    required this.title,
    required this.top,
    required this.bottom,
    required this.items,
  });
  final String title, top, bottom;
  final List<LanItem> items;

  /// Keeps the known fields only, or nothing when one of them is unusable.
  static LanBoard? read(Object? json) {
    if (json case {
      'title': final String title,
      'top': final String top,
      'bottom': final String bottom,
      'items': final List list,
    }) {
      final items = [
        for (final item in list)
          if (item case {'label': final String label})
            LanItem(
              label,
              value: item['value'] is String ? item['value'] : null,
              right: item['right'] is bool ? item['right'] : null,
            ),
      ];
      if (items.length != list.length) return null;
      return LanBoard(title: title, top: top, bottom: bottom, items: items);
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'top': top,
    'bottom': bottom,
    'items': [
      for (final item in items)
        {
          'label': item.label,
          if (item.value != null) 'value': item.value,
          if (item.right != null) 'right': item.right,
        },
    ],
  };
}

/// Caption at either end of an ordered list.
class BoardEnd extends StatelessWidget {
  const BoardEnd(this.label, {super.key, required this.top});
  final String label;
  final bool top;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      ExcludeSemantics(
        child: Icon(top ? Icons.arrow_upward : Icons.arrow_downward, size: 18),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

/// One place of the correct order, or one answer of a survey.
class BoardAnswer extends StatelessWidget {
  const BoardAnswer(this.item, {super.key, this.ordered = true});
  final LanItem item;
  final bool ordered;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (item.right case final right?) ...[
        Icon(
          right ? Icons.check_circle : Icons.cancel_outlined,
          size: 22,
          semanticLabel: switch ((ordered, right)) {
            (true, true) => 'Σωστή θέση',
            (true, false) => 'Λάθος θέση',
            (false, true) => 'Βρέθηκε',
            (false, false) => 'Δεν βρέθηκε',
          },
        ),
        const SizedBox(width: 10),
      ],
      Expanded(
        child: Text(
          item.label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      if (item.value case final value?) ...[
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .4,
          ),
          child: Text(value, textAlign: TextAlign.end),
        ),
      ],
    ],
  );
}

/// The list on a connected phone, with arrows for whoever has the turn.
class BoardView extends StatelessWidget {
  const BoardView({
    super.key,
    required this.board,
    required this.actions,
    required this.onAction,
  });
  final LanBoard board;
  final Iterable<String> actions;
  final void Function(String action) onAction;

  static String up(int i) => 'Πάνω • ${i + 1}';
  static String down(int i) => 'Κάτω • ${i + 1}';

  /// Whether the list already offers [action] beside an option.
  static bool owns(String action) =>
      action.startsWith('Πάνω • ') || action.startsWith('Κάτω • ');

  @override
  Widget build(BuildContext context) {
    final moving = actions.any(owns);
    Widget arrow(IconData icon, String action, String tooltip) => IconButton(
      tooltip: tooltip,
      onPressed: actions.contains(action) ? () => onAction(action) : null,
      icon: Icon(icon),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          board.title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (board.top.isNotEmpty) BoardEnd(board.top, top: true),
        for (final (i, item) in board.items.indexed)
          if (item.value != null)
            BoardAnswer(item, ordered: board.top.isNotEmpty)
          else
            Card(
              margin: EdgeInsets.zero,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.label,
                        semanticsLabel:
                            '${item.label == LanItem.hidden ? 'Κλειστή απάντηση' : item.label}, '
                            'θέση ${i + 1} από ${board.items.length}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (moving) ...[
                      arrow(Icons.arrow_upward, up(i), 'Πάνω • ${item.label}'),
                      arrow(
                        Icons.arrow_downward,
                        down(i),
                        'Κάτω • ${item.label}',
                      ),
                    ],
                  ],
                ),
              ),
            ),
        if (board.bottom.isNotEmpty) BoardEnd(board.bottom, top: false),
      ],
    );
  }
}
