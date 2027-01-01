import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/awake.dart';

const _screen = MethodChannel('party_battle/screen');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <Object?>[];

  setUp(() {
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_screen, (
      call,
    ) async {
      expect(call.method, 'keepOn');
      calls.add(call.arguments);
      return null;
    });
  });
  tearDown(
    () =>
        binding.defaultBinaryMessenger.setMockMethodCallHandler(_screen, null),
  );

  test('the screen sleeps only after the last holder releases it', () async {
    final host = Object(), table = Object();
    keepAwake(host, true);
    keepAwake(host, true);
    keepAwake(table, true);
    keepAwake(host, false);
    await pumpEventQueue();
    expect(calls, [true]);
    keepAwake(table, false);
    keepAwake(table, false);
    await pumpEventQueue();
    expect(calls, [true, false]);
  });

  test('a platform without the channel keeps playing', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_screen, null);
    final table = Object();
    keepAwake(table, true);
    keepAwake(table, false);
    await pumpEventQueue();
  });
}
