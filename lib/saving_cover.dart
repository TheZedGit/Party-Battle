import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Takes no taps while a locked score is being written. A write normally ends
/// within a frame, so the message appears only when one is really slow.
class SavingCover extends StatefulWidget {
  const SavingCover({super.key, required this.saving, required this.child});
  final bool saving;
  final Widget child;

  static const patience = Duration(milliseconds: 400);

  @override
  State<SavingCover> createState() => _SavingCoverState();
}

class _SavingCoverState extends State<SavingCover> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(SavingCover old) {
    super.didUpdateWidget(old);
    if (old.saving != widget.saving) _watch();
  }

  void _watch() {
    _timer?.cancel();
    _slow = false;
    if (widget.saving) {
      _timer = Timer(SavingCover.patience, () => setState(() => _slow = true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        excluding: _slow,
        child: AbsorbPointer(absorbing: widget.saving, child: widget.child),
      ),
      if (_slow)
        const Material(
          key: Key('saving-match'),
          child: Center(child: Text('Αποθήκευση…')),
        ),
    ],
  );
}
