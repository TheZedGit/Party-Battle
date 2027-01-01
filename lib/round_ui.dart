import 'package:material_ui/material_ui.dart';

import 'game_art.dart';

class RoundTimer extends StatelessWidget {
  const RoundTimer({
    super.key,
    required this.seconds,
    this.showSecondsMark = true,
  });

  final int seconds;
  final bool showSecondsMark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (!showSecondsMark) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$seconds',
            style: TextStyle(
              color: colors.primary,
              fontSize: 104,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }
    final urgent = seconds <= 5;
    final dark = colors.brightness == Brightness.dark;
    final amber = dark ? const Color(0xffffca58) : const Color(0xff805200);
    final foreground = urgent ? amber : colors.onSurface;
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          border: Border.all(
            color: urgent ? amber : colors.outlineVariant,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Icon(Icons.access_time, size: 20, color: foreground),
              Text(
                '$seconds″',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: foreground,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (urgent)
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: amber,
                  semanticLabel: 'Τελευταία δευτερόλεπτα',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class RoundGameBadge extends StatelessWidget {
  const RoundGameBadge({super.key, required this.game, required this.tint});

  final String game;
  final Color tint;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(padding: const EdgeInsets.all(6), child: GameGlyph(game)),
  );
}

/// Keep the clock and choices in place while the player reads a long prompt.
class TimedBoard extends StatelessWidget {
  const TimedBoard({
    super.key,
    required this.timer,
    required this.content,
    required this.actions,
    this.judge,
    this.status = const [],
  });
  final Widget timer;
  final List<Widget> content, actions;
  final Widget? judge;
  final List<Widget> status;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      Widget group(List<Widget> items) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: child,
            ),
        ],
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: timer),
            ),
            ...status,
            Expanded(
              child: Center(
                child: Scrollbar(
                  child: SingleChildScrollView(child: group(content)),
                ),
              ),
            ),
            if (judge != null) judge!,
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * .46),
              child: SingleChildScrollView(child: group(actions)),
            ),
          ],
        ),
      );
    },
  );
}
