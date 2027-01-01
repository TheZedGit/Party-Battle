import 'package:material_ui/material_ui.dart';

/// Text shapes rather than emoji: they tell teams apart without color, and
/// travel with the team name to scores, saves, phones and the TV.
const teamSymbols = {
  '★': 'Αστέρι',
  '◆': 'Ρόμβος',
  '●': 'Κύκλος',
  '▲': 'Τρίγωνο',
  '■': 'Τετράγωνο',
  '✚': 'Σταυρός',
};
const defaultTeamSymbols = ['★', '◆'];

String teamLabel(String symbol, String name) => '$symbol ${name.trim()}';

class TeamSymbolPicker extends StatelessWidget {
  const TeamSymbolPicker({
    super.key,
    required this.id,
    required this.team,
    required this.symbols,
    required this.onChanged,
  });

  final String id;
  final int team;
  final List<String> symbols;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    // No spacing: each chip already sits in a 48 pt tap target.
    child: Wrap(
      children: [
        for (final MapEntry(key: symbol, value: name) in teamSymbols.entries)
          ChoiceChip(
            key: Key('$id-symbol-$symbol'),
            showCheckmark: false,
            padding: const EdgeInsets.all(4),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            label: Text(
              symbol,
              style: const TextStyle(fontSize: 20),
              semanticsLabel: 'Σύμβολο ομάδας ${team == 0 ? 'Α' : 'Β'}: $name',
            ),
            selected: symbols[team] == symbol,
            onSelected: symbols[1 - team] == symbol
                ? null
                : (_) => onChanged(symbol),
          ),
      ],
    ),
  );
}
