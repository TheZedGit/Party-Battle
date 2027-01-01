import 'board.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'phases.dart';
import 'tv_page.dart';

class TvServer {
  static const _cookieName = 'party_battle_tv';
  final _random = Random.secure();
  final _displays = <String, _Display>{};
  HttpServer? _server;
  Timer? _heartbeat;
  String _state = _publicSnapshot({});
  Object? _opening;

  String get url {
    final server = _server;
    return server == null
        ? ''
        : 'http://${server.address.address}:${server.port}';
  }

  Future<void> start(
    String ip,
    void Function(String id, String code) onRequest,
  ) async {
    if (_server != null || _opening != null) {
      throw StateError('Η προβολή TV είναι ήδη ενεργή.');
    }
    final address = InternetAddress.tryParse(ip);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        !_localAddress(address)) {
      throw ArgumentError.value(
        ip,
        'ip',
        'Χρειάζεται ιδιωτική διεύθυνση IPv4.',
      );
    }
    final opening = Object();
    _opening = opening;
    try {
      final server = await HttpServer.bind(address, 0);
      if (!identical(_opening, opening)) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.listen((request) => _handle(request, onRequest));
      _heartbeat = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _broadcast(),
      );
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
  }

  static bool _localAddress(InternetAddress address) {
    final bytes = address.rawAddress;
    return address.isLoopback ||
        bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168);
  }

  void approve(String id) {
    for (final display in _displays.values) {
      if (display.id == id) display.approved = true;
    }
  }

  void revoke(String id) {
    final revoked = _displays.values
        .where((display) => display.id == id)
        .firstOrNull;
    if (revoked == null) return;
    _displays.remove(revoked.token);
    for (final stream in revoked.streams) {
      stream.closing = true;
      if (!stream.sending) unawaited(_end(stream.response));
    }
    revoked.streams.clear();
  }

  void publish(Map<String, dynamic> publicState) {
    final snapshot = _publicSnapshot(publicState);
    if (snapshot == _state) return;
    _state = snapshot;
    _broadcast();
  }

  Future<void> close() async {
    _opening = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    for (final display in _displays.values) {
      for (final stream in display.streams) {
        stream.closing = true;
      }
    }
    _displays.clear();
    final server = _server;
    _server = null;
    _state = _publicSnapshot({});
    await server?.close(force: true);
  }

  String _token() => base64Url
      .encode(List.generate(24, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  void _handle(
    HttpRequest request,
    void Function(String id, String code) onRequest,
  ) {
    final response = request.response;
    response.headers
      ..set('cache-control', 'no-store')
      ..set('x-content-type-options', 'nosniff')
      ..set('x-frame-options', 'DENY')
      ..set('referrer-policy', 'no-referrer')
      ..set('cross-origin-resource-policy', 'same-origin');

    final origin = request.headers['origin'];
    final fetchSite = request.headers['sec-fetch-site'];
    final host = request.headers[HttpHeaders.hostHeader];
    if (host == null ||
        host.length != 1 ||
        'http://${host.single}' != url ||
        (origin != null && (origin.length != 1 || origin.single != url)) ||
        (fetchSite != null &&
            (fetchSite.length != 1 ||
                !const {'none', 'same-origin'}.contains(fetchSite.single)))) {
      _reply(response, HttpStatus.forbidden);
      return;
    }

    final path = request.uri.path;
    if (path == '/' && request.method == 'GET') {
      final nonce = _token();
      response.headers.set(
        'content-security-policy',
        "default-src 'none'; script-src 'nonce-$nonce'; "
            "style-src 'nonce-$nonce'; connect-src 'self'; "
            "base-uri 'none'; frame-ancestors 'none'; form-action 'none'",
      );
      response.headers.contentType = ContentType.html;
      _reply(response, HttpStatus.ok, tvPage.replaceAll('__NONCE__', nonce));
      return;
    }

    final cookie = request.cookies.where(
      (cookie) => cookie.name == _cookieName,
    );
    final display = cookie.isEmpty ? null : _displays[cookie.first.value];
    if (path == '/pair' && request.method == 'POST') {
      if (request.headers['x-party-battle-tv']?.join() != '1') {
        _reply(response, HttpStatus.forbidden);
        return;
      }
      if (display != null) {
        _pairReply(response, display);
        return;
      }
      if (_displays.length >= 32) {
        _reply(response, HttpStatus.serviceUnavailable);
        return;
      }
      var code = '';
      do {
        code = (_random.nextInt(900000) + 100000).toString();
      } while (_displays.values.any((display) => display.code == code));
      final pairing = _Display(_token(), code, _token());
      _displays[pairing.token] = pairing;
      onRequest(pairing.id, pairing.code);
      _pairReply(response, pairing);
      return;
    }
    if (request.method != 'GET' || (path != '/state' && path != '/events')) {
      _reply(response, HttpStatus.notFound);
      return;
    }
    if (display == null || !display.approved) {
      _reply(
        response,
        display == null ? HttpStatus.unauthorized : HttpStatus.forbidden,
      );
      return;
    }
    if (path == '/state') {
      response.headers.contentType = ContentType.json;
      _reply(response, HttpStatus.ok, _state);
      return;
    }
    if (display.streams.length >= 4) {
      _reply(response, HttpStatus.serviceUnavailable);
      return;
    }
    response.headers.contentType = ContentType(
      'text',
      'event-stream',
      charset: 'utf-8',
    );
    response.bufferOutput = false;
    final stream = _TvStream(response);
    display.streams.add(stream);
    void detach() {
      stream.closing = true;
      display.streams.remove(stream);
    }

    unawaited(
      response.done.then<void>(
        (_) => detach(),
        onError: (Object error, StackTrace stack) => detach(),
      ),
    );
    unawaited(_send(display, stream));
  }

  void _pairReply(HttpResponse response, _Display display) {
    response.cookies.add(
      Cookie(_cookieName, display.token)
        ..httpOnly = true
        ..sameSite = SameSite.strict
        ..path = '/',
    );
    response.headers.contentType = ContentType.json;
    _reply(
      response,
      HttpStatus.ok,
      jsonEncode({'code': display.code, 'approved': display.approved}),
    );
  }

  void _reply(HttpResponse response, int status, [String? body]) {
    response.statusCode = status;
    if (body != null) response.write(body);
    unawaited(_end(response));
  }

  Future<void> _end(HttpResponse response) async {
    try {
      await response.close();
    } on IOException {
      // The display already disconnected.
    } on StateError {
      // The response was already closed during server shutdown.
    }
  }

  void _broadcast() {
    for (final display in _displays.values) {
      for (final stream in display.streams.toList()) {
        unawaited(_send(display, stream));
      }
    }
  }

  Future<void> _send(_Display display, _TvStream stream) async {
    if (stream.closing) return;
    if (stream.sending) {
      stream.pending = true;
      return;
    }
    stream.sending = true;
    try {
      do {
        stream.pending = false;
        stream.response.write('data: $_state\n\n');
        await stream.response.flush();
      } while (stream.pending && !stream.closing);
    } on IOException {
      stream.closing = true;
    } on StateError {
      stream.closing = true;
    } finally {
      stream.sending = false;
      if (stream.closing) {
        display.streams.remove(stream);
        // The flush owns the response sink until it completes.
        await _end(stream.response);
      }
    }
  }
}

class _Display {
  _Display(this.id, this.code, this.token);

  final String id;
  final String code;
  final String token;
  final streams = <_TvStream>{};
  bool approved = false;
}

class _TvStream {
  _TvStream(this.response);

  final HttpResponse response;
  bool sending = false;
  bool pending = false;
  bool closing = false;
}

String _publicSnapshot(Map<String, dynamic> state) {
  List<T> firstTwo<T>(Object? value) =>
      value is List ? value.whereType<T>().take(2).toList() : <T>[];

  final seconds = state['seconds'];
  final active = state['active'];
  return jsonEncode({
    'game': state['game'] is String ? state['game'] : '',
    'phase': switch (state['phase']) {
      final String phase => phaseLabel(phase),
      _ => '',
    },
    'round': state['round'] is String ? state['round'] : null,
    'teams': firstTwo<String>(state['teams']),
    'scores': firstTwo<int>(state['scores']),
    'seconds': seconds is int && seconds >= 0 ? seconds : null,
    'active': active is int && (active == 0 || active == 1) ? active : null,
    'prompt': state['prompt'] is String ? state['prompt'] : null,
    'board': LanBoard.read(state['board'])?.toJson(),
    'paused': state['paused'] == true,
  });
}
