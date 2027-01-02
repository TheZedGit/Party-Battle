import 'package:material_ui/material_ui.dart';

const correctColor = Color(0xff1c7c47), wrongColor = Color(0xffb3261e);

/// Shows every decision for a moment around the edge of the screen. It never
/// takes a tap and never delays the next card.
class CueFlash extends StatefulWidget {
  const CueFlash({super.key, required this.child});
  final Widget child;

  static const length = Duration(milliseconds: 500);

  static void show(BuildContext context, {required bool correct}) =>
      context.findAncestorStateOfType<_CueFlashState>()?._show(correct);

  @override
  State<CueFlash> createState() => _CueFlashState();
}

class _CueFlashState extends State<CueFlash>
    with SingleTickerProviderStateMixin {
  // A fade moves nothing, so it also stays with reduced motion.
  late final _fade =
      AnimationController(
        vsync: this,
        duration: CueFlash.length,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status.isCompleted) setState(() => _correct = null);
      });
  late final _curve = CurvedAnimation(parent: _fade, curve: Curves.easeInCubic);
  late final _opacity = ReverseAnimation(_curve);
  bool? _correct;

  void _show(bool correct) {
    setState(() => _correct = correct);
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _curve.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_correct case final correct?)
        IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: FadeTransition(opacity: _opacity, child: _edge(correct)),
            ),
          ),
        ),
    ],
  );

  Widget _edge(bool correct) {
    final color = correct ? correctColor : wrongColor;
    return DecoratedBox(
      key: Key(correct ? 'flash-correct' : 'flash-wrong'),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        border: Border.all(color: color, width: 12),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: CircleAvatar(
              radius: 30,
              backgroundColor: color,
              foregroundColor: Colors.white,
              // The mark tells the two apart without the colour.
              child: Icon(correct ? Icons.check : Icons.close, size: 40),
            ),
          ),
        ),
      ),
    );
  }
}

/// The decision on a card, for as long as the card stays on the screen.
class Verdict extends StatelessWidget {
  const Verdict(this.text, {super.key, required this.correct});
  final String text;
  final bool correct;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: correct ? correctColor : wrongColor,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(correct ? Icons.check : Icons.close, color: Colors.white),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
