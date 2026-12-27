import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';

const _timeout = Duration(seconds: 5);
const _maxPeers = 16;
const _maxMessageBytes = 16 * 1024;
final _random = Random.secure();

bool _private(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return false;
  final bytes = address.rawAddress;
  return bytes[0] == 10 ||
      (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
      (bytes[0] == 192 && bytes[1] == 168);
}

bool _allowed(InternetAddress address) =>
    _private(address) || address.address == '127.0.0.1';

Future<List<String>> localAddresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  return interfaces
      .expand((interface) => interface.addresses)
      .where(_private)
      .map((address) => address.address)
      .toSet()
      .toList()
    ..sort();
}

Uri _endpoint(String address) {
  final parts = address.split(':');
  final ip = InternetAddress.tryParse(parts.first);
  final port = parts.length == 2 ? int.tryParse(parts.last) : null;
  if (ip == null ||
      !_allowed(ip) ||
      ip.address != parts.first ||
      port == null ||
      port < 1 ||
      port > 65535 ||
      '$port' != parts.last) {
    throw ArgumentError.value(address, 'address');
  }
  return Uri(scheme: 'wss', host: ip.address, port: port, path: '/play');
}

String _pin(X509Certificate certificate) =>
    sha256.convert(certificate.der).toString();

(String, String, String) _newIdentity() {
  final keys = CryptoUtils.generateRSAKeyPair(keySize: 2048);
  final privateKey = keys.privateKey as RSAPrivateKey;
  final publicKey = keys.publicKey as RSAPublicKey;
  final csr = X509Utils.generateRsaCsrPem(
    {'CN': 'Party Battle'},
    privateKey,
    publicKey,
  );
  final certificate = X509Utils.generateSelfSignedCertificate(
    privateKey,
    csr,
    1,
  );
  final der = base64.decode(
    certificate
        .split(RegExp(r'\r?\n'))
        .where((line) => !line.startsWith('-----'))
        .join(),
  );
  return (
    certificate,
    CryptoUtils.encodeRSAPrivateKeyToPem(privateKey),
    sha256.convert(der).toString(),
  );
}

Map<String, dynamic>? _decode(Object? data) {
  if (data is! String || data.length > _maxMessageBytes) return null;
  if (utf8.encode(data).length > _maxMessageBytes) return null;
  try {
    final decoded = jsonDecode(data);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

void _send(WebSocket socket, Map<String, dynamic> message) {
  final encoded = jsonEncode(message);
  if (utf8.encode(encoded).length > _maxMessageBytes) {
    throw ArgumentError('LAN message exceeds the size limit');
  }
  socket.add(encoded);
}

Future<void> _closeSocket(WebSocket socket, [int? code]) async {
  try {
    await socket.close(code).timeout(_timeout);
  } on IOException {
    return;
  } on TimeoutException {
    return;
  }
}

class PhoneServer {
  final _peers = <String, WebSocket>{};
  HttpServer? _server;
  Future<void>? _starting;
  void Function(String)? _onLost;
  String? _fingerprint;

  String get address {
    final server = _server;
    if (server == null) throw StateError('LAN server is closed');
    return '${server.address.address}:${server.port}';
  }

  String get fingerprint =>
      _fingerprint ?? (throw StateError('LAN server is closed'));

  Future<void> start(
    String ip,
    void Function(String peer, Map<String, dynamic> message) onMessage,
    void Function(String peer) onLost,
  ) async {
    final address = InternetAddress.tryParse(ip);
    if (address == null || !_allowed(address) || address.address != ip) {
      throw ArgumentError.value(ip, 'ip');
    }
    if (_server != null || _starting != null) {
      throw StateError('LAN server has already started');
    }
    final starting = _start(address, onMessage, onLost);
    _starting = starting;
    try {
      await starting;
    } finally {
      _starting = null;
    }
  }

  Future<void> _start(
    InternetAddress address,
    void Function(String, Map<String, dynamic>) onMessage,
    void Function(String) onLost,
  ) async {
    final (certificate, key, fingerprint) = await Isolate.run(_newIdentity);
    final context = SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(ascii.encode(certificate))
      ..usePrivateKeyBytes(ascii.encode(key));
    final server = await HttpServer.bindSecure(
      address,
      0,
      context,
      backlog: 16,
    );
    server.idleTimeout = _timeout;
    _server = server;
    _fingerprint = fingerprint;
    _onLost = onLost;
    var pending = 0;
    server.listen((request) async {
      if (request.method != 'GET' ||
          request.uri.toString() != '/play' ||
          !WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      if (request.headers['origin'] != null) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      if (_server != server || _peers.length + pending >= _maxPeers) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
        await request.response.close();
        return;
      }
      pending++;
      WebSocket socket;
      try {
        socket = await WebSocketTransformer.upgrade(
          request,
          compression: CompressionOptions.compressionOff,
        );
      } on IOException {
        return;
      } finally {
        pending--;
      }
      if (_server != server) {
        await _closeSocket(socket);
        return;
      }
      final peer = base64UrlEncode(
        List.generate(18, (_) => _random.nextInt(256)),
      );
      _peers[peer] = socket;
      socket.pingInterval = _timeout;
      socket.listen(
        (data) {
          if (_peers[peer] != socket) return;
          final message = _decode(data);
          if (message == null) {
            _remove(peer, WebSocketStatus.invalidFramePayloadData);
          } else {
            onMessage(peer, message);
          }
        },
        onError: (Object _) => _remove(peer),
        onDone: () => _remove(peer),
        cancelOnError: true,
      );
    });
  }

  void send(String peer, Map<String, dynamic> message) {
    final socket = _peers[peer];
    if (socket != null) _send(socket, message);
  }

  void drop(String peer) => _remove(peer, WebSocketStatus.policyViolation);

  void _remove(String peer, [int? code]) {
    final socket = _peers.remove(peer);
    if (socket == null) return;
    unawaited(_closeSocket(socket, code));
    _onLost?.call(peer);
  }

  Future<void> close() async {
    final starting = _starting;
    if (starting != null) {
      try {
        await starting;
      } on Exception {
        return;
      }
    }
    final server = _server;
    if (server == null) return;
    _server = null;
    _fingerprint = null;
    final peers = Map.of(_peers);
    _peers.clear();
    final onLost = _onLost;
    _onLost = null;
    final closing = [
      server.close(force: true),
      for (final socket in peers.values)
        _closeSocket(socket, WebSocketStatus.goingAway),
    ];
    for (final peer in peers.keys) {
      onLost?.call(peer);
    }
    await Future.wait(closing);
  }
}

class PhoneClient {
  HttpClient? _http;
  WebSocket? _socket;

  Future<String> probe(String address) async {
    final uri = _endpoint(address);
    String? fingerprint;
    final task = await SecureSocket.startConnect(
      uri.host,
      uri.port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (certificate) {
        fingerprint = _pin(certificate);
        return false;
      },
    );
    try {
      final socket = await task.socket.timeout(_timeout);
      socket.destroy();
    } on HandshakeException {
      final observed = fingerprint;
      if (observed != null) return observed;
      rethrow;
    } finally {
      task.cancel();
    }
    throw StateError('LAN server did not present a verifiable fingerprint');
  }

  Future<void> connect(
    String address,
    String fingerprint,
    void Function(Map<String, dynamic> message) onMessage,
    void Function() onLost,
  ) async {
    final uri = _endpoint(address);
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint)) {
      throw ArgumentError.value(fingerprint, 'fingerprint');
    }
    if (_http != null) throw StateError('LAN client has already connected');
    final context = SecurityContext(withTrustedRoots: false);
    final http = HttpClient(context: context)
      ..findProxy = ((_) => 'DIRECT')
      ..connectionTimeout = _timeout;
    http.connectionFactory = (target, proxyHost, proxyPort) {
      if (target.scheme != 'https' ||
          target.host != uri.host ||
          target.port != uri.port ||
          proxyHost != null ||
          proxyPort != null) {
        throw const SocketException('Unexpected LAN connection target');
      }
      return SecureSocket.startConnect(
        uri.host,
        uri.port,
        context: context,
        onBadCertificate: (certificate) => _pin(certificate) == fingerprint,
      );
    };
    _http = http;
    WebSocket? socket;
    try {
      final connecting =
          WebSocket.connect(
            uri.toString(),
            customClient: http,
            compression: CompressionOptions.compressionOff,
          ).then((connection) {
            if (_http != http) {
              unawaited(_closeSocket(connection));
              throw StateError('LAN connection was closed');
            }
            return connection;
          });
      socket = await connecting.timeout(_timeout);
    } catch (_) {
      if (_http == http) _http = null;
      http.close(force: true);
      rethrow;
    }
    if (_http != http) {
      await _closeSocket(socket);
      throw StateError('LAN connection was closed');
    }
    _socket = socket;
    socket.pingInterval = _timeout;
    void lost([int? code]) {
      if (_socket != socket) return;
      _socket = null;
      _http = null;
      http.close(force: true);
      unawaited(_closeSocket(socket!, code));
      onLost();
    }

    socket.listen(
      (data) {
        if (_socket != socket) return;
        final message = _decode(data);
        if (message == null) {
          lost(WebSocketStatus.invalidFramePayloadData);
        } else {
          onMessage(message);
        }
      },
      onError: (Object _) => lost(),
      onDone: lost,
      cancelOnError: true,
    );
  }

  void send(Map<String, dynamic> message) {
    final socket = _socket;
    if (socket != null) _send(socket, message);
  }

  Future<void> close() async {
    final socket = _socket;
    _socket = null;
    _http?.close(force: true);
    _http = null;
    if (socket != null) {
      await _closeSocket(socket, WebSocketStatus.normalClosure);
    }
  }
}
