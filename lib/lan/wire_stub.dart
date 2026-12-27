Future<List<String>> localAddresses() async => [];

Never _unsupported() => throw UnsupportedError('LAN requires the native app');

class PhoneServer {
  Future<void> start(
    String ip,
    void Function(String peer, Map<String, dynamic> message) onMessage,
    void Function(String peer) onLost,
  ) async => _unsupported();

  String get address => _unsupported();
  String get fingerprint => _unsupported();
  void send(String peer, Map<String, dynamic> message) => _unsupported();
  void drop(String peer) {}
  Future<void> close() async {}
}

class PhoneClient {
  Future<String> probe(String address) async => _unsupported();

  Future<void> connect(
    String address,
    String fingerprint,
    void Function(Map<String, dynamic> message) onMessage,
    void Function() onLost,
  ) async => _unsupported();

  void send(Map<String, dynamic> message) => _unsupported();
  Future<void> close() async {}
}
