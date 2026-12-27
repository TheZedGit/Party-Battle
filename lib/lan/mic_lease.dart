/// Round-trip grants use the client's monotonic time, never a remote clock.
class MicLease {
  MicLease(this.now);
  final Duration Function() now;
  int _nonce = 0;
  Duration? _sent, _until;
  Object? _epoch, _session;
  Duration remaining() => (_until ?? Duration.zero) - now();
  bool get valid => _until != null && remaining() > Duration.zero;

  void clear() {
    _sent = _until = null;
    _session = _epoch = null;
  }

  Map<String, dynamic>? probe(Map<String, dynamic> state) {
    if (state['role'] != 'judge' ||
        state['judgeWords'] is! List ||
        state['handoff'] != false ||
        state['paused'] != false ||
        state['session'] is! String ||
        state['epoch'] is! int) {
      clear();
      return null;
    }
    if (_epoch != state['epoch'] || _session != state['session']) clear();
    _epoch = state['epoch'];
    _session = state['session'];
    final time = now();
    if (_sent != null && time - _sent! < const Duration(milliseconds: 750))
      return null;
    _sent = time;
    return {
      'type': 'mic',
      'session': _session,
      'epoch': _epoch,
      'nonce': ++_nonce,
    };
  }

  bool accept(Map<String, dynamic> reply) {
    if (_sent == null ||
        reply['micGrant'] != _nonce ||
        reply['epoch'] != _epoch ||
        reply['session'] != _session ||
        now() - _sent! >= const Duration(seconds: 1))
      return false;
    _until = _sent! + const Duration(seconds: 3);
    return true;
  }
}
