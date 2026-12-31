import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const read = (path) => readFileSync(new URL('../' + path, import.meta.url), 'utf8');
const swift = read('ios/Runner/AppDelegate.swift');
const judge = swift.slice(swift.indexOf('private final class JudgeSpeech'),
  swift.indexOf('private final class GameFeedback'));

test('iOS judge uses the bundled model and 16 kHz microphone PCM', () => {
  assert.doesNotMatch(swift, /import Speech|SFSpeech/);
  const plist = read('ios/Runner/Info.plist');
  assert.match(plist, /NSMicrophoneUsageDescription/);
  assert.doesNotMatch(plist, /NSSpeechRecognitionUsageDescription/);
  assert.match(judge, /Bundle\.main\.url\(forResource: "ggml-small-q5_1", withExtension: "bin"\)/);
  assert.match(judge, /requestRecordPermission/);
  assert.match(judge, /modelQueue\.async[\s\S]*pb_prepare/);
  assert.match(judge, /commonFormat: \.pcmFormatFloat32, sampleRate: 16_000, channels: 1/);
  assert.match(judge, /AVAudioConverter[\s\S]*installTap[\s\S]*converter\.convert[\s\S]*floatChannelData/);
  assert.doesNotMatch(judge, /URLSession|AVAudioFile|AVAudioRecorder/);
});

test('Flutter judge events and audio capture respect the session lease', () => {
  for (const method of ['party_battle/judge', 'uptime', 'start', 'renew', 'stop']) {
    assert.ok(judge.includes('"' + method + '"'), method);
  }
  assert.match(judge, /lease\.renew\(deadline\)/);
  assert.match(judge, /if DispatchTime\.now\(\) < deadline \{\s+pb_feed/);
  assert.match(judge, /canContinue\(current\)[\s\S]*pb_poll\(current\.generation\)/);
  assert.match(judge, /payload: \[String: Any\] = \["id": current\.id, "text": transcript, "segment": true\]/);
  assert.match(judge, /"text", arguments: payload/);
  assert.match(judge, /lease\.close\(\)[\s\S]*pb_stop\(current\.generation\)[\s\S]*removeTap/);
  assert.match(judge, /"ended", arguments: \["id": current\.id\]/);
  for (const notification of ['didEnterBackgroundNotification', 'AVAudioEngineConfigurationChange',
    'interruptionNotification']) {
    assert.ok(judge.includes(notification), notification);
  }
});

test('Xcode builds and links the local Whisper bridge for Runner', () => {
  assert.match(read('ios/Runner/Runner-Bridging-Header.h'), /\.\.\/\.\.\/native\/pb_whisper\.h/);
  const project = read('ios/Runner.xcodeproj/project.pbxproj');
  const phases = project.match(/Build configuration list for PBXNativeTarget "Runner"[^]*?buildPhases = \(([^]*?)\);/)?.[1];
  assert.ok(phases);
  const whisper = phases.indexOf('/* Build Whisper */');
  assert.ok(whisper >= 0);
  assert.ok(phases.indexOf('/* Sources */') > whisper);
  assert.ok(phases.indexOf('/* Thin Binary */') > whisper);
  assert.match(project, /UNLOCALIZED_RESOURCES_FOLDER_PATH}\/ggml-small-q5_1\.bin/);
  assert.match(project, /UNLOCALIZED_RESOURCES_FOLDER_PATH}\/ggml-silero-v5\.1\.2\.bin/);
  assert.match(project, /build_whisper_ios\.sh/);
  assert.match(project, /\$\(BUILT_PRODUCTS_DIR\)\/libparty_whisper\.a/);
  assert.equal((project.match(/"-lc\+\+"/g) || []).length, 3);
  assert.equal((project.match(/,-framework,Accelerate/g) || []).length, 3);
});
