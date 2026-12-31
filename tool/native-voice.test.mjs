import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

const android = await readFile(new URL(
  '../android/app/src/main/kotlin/gr/partybattle/party_battle/MainActivity.kt',
  import.meta.url,
), 'utf8');
const ios = await readFile(new URL('../ios/Runner/AppDelegate.swift', import.meta.url), 'utf8');

test('Android limits candidate requests and final payloads to opted-in sessions', () => {
  assert.match(android, /"start" -> start\(id, duration, call.argument<Any>\("wordplay"\) == true, result\)/);
  assert.match(android, /Listening\(id, SystemClock.elapsedRealtime\(\) \+ ms, result, wordplay\)/);
  assert.match(android, /if \(session.wordplay\) \{\s+putExtra\(RecognizerIntent.EXTRA_MAX_RESULTS, 3\)/);
  assert.match(android, /onPartialResults\(partialResults: Bundle\?\) = sendText\(session, partialResults\)/);
  assert.match(android, /sendText\(session, results, isFinal = true\)/);
  assert.match(android, /if \(session.wordplay && isFinal\) \{\s+payload\["alternatives"\] = hypotheses.take\(3\).drop\(1\)/);
  assert.match(android, /\.map \{ it.trim\(\) \}\s+\.filter \{ it.isNotEmpty\(\) && it != transcript.trim\(\) \}\s+\.distinct\(\)/);
  assert.match(android, /invokeMethod\("text", payload\)/);
});

test('iOS preserves the best transcript and adds alternatives only for opted-in final results', () => {
  assert.match(ios, /arguments\["wordplay"\] as\? NSNumber/);
  assert.match(ios, /CFGetTypeID\(option\) == CFBooleanGetTypeID\(\) && option.boolValue/);
  assert.match(ios, /wordplay: wordplay/);
  assert.match(ios, /self.wordplay = wordplay/);
  assert.match(ios, /let transcript = result.bestTranscription.formattedString/);
  assert.match(ios, /if current.wordplay && result.isFinal \{\s+var seen:[^\r\n]+\s+payload\["alternatives"\] = Array\(result.transcriptions.prefix\(3\)/);
  assert.match(ios, /var seen: Set<String> = \[transcript.trimmingCharacters\(in: .whitespacesAndNewlines\)\]/);
  assert.match(ios, /!\$0.isEmpty && seen.insert\(\$0\).inserted\s*}\s*\.prefix\(2\)/);
  assert.match(ios, /invokeMethod\("text", arguments: payload\)/);
});
