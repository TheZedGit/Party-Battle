import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/mic_lease.dart';

void main() {
  test('Only a recent grant for this judge and phase can enable the mic', () {
    var ms = 0;
    final lease = MicLease(() => Duration(milliseconds: ms));
    final state = {
      'session': 'abc',
      'epoch': 7,
      'role': 'judge',
      'handoff': false,
      'paused': false,
      'judgeWords': ['πόλη'],
    };
    final probe = lease.probe(state)!;
    final grant = {...probe, 'micGrant': probe['nonce']};
    expect(lease.accept({...grant, 'session': 'other'}), isFalse);
    expect(lease.accept({...grant, 'epoch': 6}), isFalse);
    ms = 500;
    expect(lease.accept(grant), isTrue);
    expect(lease.remaining().inMilliseconds, 2500);
    ms = 1100;
    expect(lease.accept(grant), isFalse);
    ms = 3000;
    expect(lease.valid, isFalse);
    final fresh = lease.probe(state)!;
    expect(lease.accept({...fresh, 'micGrant': fresh['nonce']}), isTrue);
    expect(lease.probe({...state, 'role': 'actor'}), isNull);
    expect(lease.valid, isFalse);
    expect(lease.accept({...fresh, 'micGrant': fresh['nonce']}), isFalse);
    expect(lease.probe({...state, 'paused': true}), isNull);
    expect(lease.probe({...state, 'handoff': true}), isNull);
  });
}
