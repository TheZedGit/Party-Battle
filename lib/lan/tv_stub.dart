class TvServer {
  String get url => '';

  Future<void> start(
    String ip,
    void Function(String id, String code) onRequest,
  ) async {
    throw UnsupportedError('Η προβολή TV χρειάζεται την εφαρμογή Host.');
  }

  void approve(String id) {}
  void revoke(String id) {}
  void publish(Map<String, dynamic> publicState) {}
  Future<void> close() async {}
}
