import 'dart:async';

import 'package:flutter/services.dart';

import '../judge_rules.dart';
import '../wordplay_hypotheses.dart';

/// One local, on-device Wordplay recognition session for the voice check.
class VoiceListener {
  static const _channel = MethodChannel('party_battle/judge');
  static int _sequence = 0;
  static VoiceListener? _owner;

  String? _id;
  bool _disposed = false;
  bool _hasSpeech = false;
  bool _hasExpectedSpeech = false;
  bool _detectedFromAlternatives = false;

  bool get hasSpeech => _hasSpeech;
  bool get hasExpectedSpeech => _hasExpectedSpeech;
  bool get detectedFromAlternatives => _detectedFromAlternatives;

  Future<bool> start(
    String term,
    void Function() onHit,
    void Function() onEnded, {
    String? expected,
  }) async {
    if (_disposed) return false;
    final previous = _owner;
    if (previous != null) unawaited(previous.stop());

    final id = 'voice-check-${++_sequence}';
    _id = id;
    _owner = this;
    _hasSpeech = false;
    _hasExpectedSpeech = false;
    _detectedFromAlternatives = false;
    var hit = false;
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      if (_id != id || args is! Map || args['id'] != id) return;

      switch (call.method) {
        case 'ended':
          _clearSession();
          onEnded();
        case 'text':
          final text = args['text'];
          if (text is! String || normalizeSpeech(text).isEmpty) return;
          _hasSpeech = true;
          if (!_hasExpectedSpeech && expected != null) {
            _hasExpectedSpeech = matchingSpeechExamples(text, [
              expected,
            ]).isNotEmpty;
          }
          if (hit && !_detectedFromAlternatives) return;
          final match = matchWordplayHypotheses(text, [
            term,
          ], alternatives: args['alternatives']);
          if (match == null) return;
          _detectedFromAlternatives = match.fromAlternatives;
          if (!hit) {
            hit = true;
            onHit();
          }
      }
    });

    final started = await _invoke('start', id, ms: 10000);
    if (_id != id) return false;
    if (!started) _clearSession();
    return started;
  }

  Future<void> stop() async {
    final id = _id;
    if (id == null) return;
    _clearSession();
    // Both native handlers accept stop while permission or recognition is
    // pending. The channel delivers start and stop to native in send order.
    await _invoke('stop', id);
  }

  void dispose() {
    _disposed = true;
    unawaited(stop());
  }

  void _clearSession() {
    _id = null;
    if (!identical(_owner, this)) return;
    _owner = null;
    _channel.setMethodCallHandler(null);
  }

  Future<bool> _invoke(String method, String id, {int? ms}) async {
    try {
      return await _channel.invokeMethod<bool>(method, {
            'id': id,
            if (ms != null) 'ms': ms,
            if (method == 'start') 'wordplay': true,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
