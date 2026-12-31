import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const read = f => readFileSync(new URL('../' + f, import.meta.url), 'utf8');
test('Both targets and recorded tests load the pinned multilingual weights', () => {
  const prep = read('tool/prepare_whisper.py');
  const hashes = [...prep.matchAll(/^(?:VAD_)?DIGEST = "([a-f0-9]{64})"/gm)].map(match => match[1]);
  const revision = prep.match(/^REV = "([a-f0-9]{40})"/m)[1];
  assert.ok(read('native/CMakeLists.txt').includes(revision));
  assert.equal(hashes.length, 2);
  for (const hash of hashes) {
    assert.ok(read('tool/build_whisper_ios.sh').includes(hash));
    assert.ok(read('android/app/src/main/kotlin/gr/partybattle/party_battle/PartyWhisper.kt').includes(hash));
  }
  assert.match(read('tool/mobile_whisper.py'), /verify\(WEIGHTS, DIGEST\)/);
  assert.match(read('tool/voice_bench.py'), /MobileWhisper\(args.library\)/);
  assert.doesNotMatch(read('tool/voice_bench.py'), /faster_whisper|WhisperModel/);
  assert.match(read('native/pb_whisper.cpp'), /params.language = "el"/);
});
test('Recorded runs use the same stream functions and no alternate recognizer', () => {
  const android = read('native/android_jni.cpp');
  const ios = read('ios/Runner/AppDelegate.swift');
  const host = read('tool/mobile_whisper.py');
  for (const fn of ['pb_prepare','pb_begin','pb_feed','pb_poll','pb_stop']) {
    for (const target of [android, ios, host]) assert.ok(target.includes(fn), fn);
  }
  assert.doesNotMatch(read('lib/judge.dart'), /alternatives/);
});
