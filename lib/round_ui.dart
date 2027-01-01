import 'dart:async';

import 'package:flutter/gestures.dart';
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

/// The way out when the captains disagree: cards in dispute score nothing.
class NoAgreement extends StatelessWidget {
  const NoAgreement({
    super.key,
    required this.settled,
    required this.onPressed,
  });
  final bool settled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => settled
      ? const Text(
          'Χωρίς συμφωνία, ό,τι αμφισβητήθηκε δίνει 0 πόντους και στις δύο ομάδες.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.35),
        )
      : OutlinedButton(
          onPressed: onPressed,
          child: const Text('Δεν συμφωνούμε · 0 πόντοι'),
        );
}

/// Drops taps meant for the screen that was there when the time ran out.
class LateTapGuard extends StatefulWidget {
  const LateTapGuard({
    super.key,
    required this.phase,
    required this.seconds,
    required this.child,
  });
  static const hold = Duration(milliseconds: 600);
  final String phase;
  final int? seconds;
  final Widget child;

  @override
  State<LateTapGuard> createState() => _LateTapGuardState();
}

class _LateTapGuardState extends State<LateTapGuard> {
  final _fingers = <int>{};
  Timer? _timer;

  @override
  void didUpdateWidget(LateTapGuard old) {
    super.didUpdateWidget(old);
    final left = old.seconds, now = widget.seconds;
    if (left == null || left > 1 || old.phase == 'countdown') return;
    // Still counting down the same clock: nothing ran out.
    if (now != null && now > 0 && now <= left) return;
    _fingers.toList().forEach(GestureBinding.instance.cancelPointer);
    _timer?.cancel();
    _timer = Timer(LateTapGuard.hold, () => setState(() => _timer = null));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) => _fingers.add(e.pointer),
    onPointerUp: (e) => _fingers.remove(e.pointer),
    onPointerCancel: (e) => _fingers.remove(e.pointer),
    child: AbsorbPointer(absorbing: _timer != null, child: widget.child),
  );
}

/// Warns before a secret card, since a screen reader says it out loud.
class SecretCardWarning extends StatelessWidget {
  const SecretCardWarning({super.key, required this.game});
  final String game;

  @override
  Widget build(BuildContext context) {
    final warning = switch (game) {
      'Wordplay' || 'Charades' =>
        'Ο αναγνώστης οθόνης θα πει δυνατά την κρυφή κάρτα. Πριν συνεχίσεις, βάλε ακουστικά.',
      'Head Guess' =>
        'Με ενεργό αναγνώστη οθόνης, ο παίκτης θα ακούσει τη λέξη που μαντεύει. Απενεργοποιήστε τον ή δώστε ακουστικά στον συμπαίκτη που χειρίζεται τα πλήκτρα.',
      _ => null,
    };
    if (warning == null || !MediaQuery.accessibleNavigationOf(context)) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.tertiaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.headphones, color: colors.onTertiaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  warning,
                  style: TextStyle(
                    color: colors.onTertiaryContainer,
                    fontSize: 16,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
