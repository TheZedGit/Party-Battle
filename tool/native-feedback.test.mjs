import assert from 'node:assert/strict'
import { cpSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { spawnSync } from 'node:child_process'
import { test } from 'node:test'

const root = new URL('../', import.meta.url)
const read = (file) => readFileSync(new URL(file, root), 'utf8')
const androidDir = 'android/app/src/main/kotlin/gr/partybattle/party_battle/'
const cues = ['correct', 'wrong', 'timeout', 'power', 'reward', 'warning']

test('native Flutter endpoints validate feedback requests before dispatch', () => {
  const android = read(androidDir + 'GameFeedback.kt')
  const ios = read('ios/Runner/AppDelegate.swift').split('private final class GameFeedback')[1]
  assert.ok(ios, 'Missing iOS feedback bridge')
  for (const source of [android, ios]) {
    assert.match(source, /"party_battle\/feedback"/)
    assert.match(source, /call\.method [!=]= "play"/)
    assert.match(source, /[nN]otImplemented/)
    for (const cue of cues) assert.ok(source.includes(`"${cue}"`), cue)
    assert.match(source, /(?:arguments|it)\["cue"\] as\? String/)
    assert.match(source, /(?:arguments|it)\["sound"\] as\? (?:Boolean|NSNumber)/)
    assert.match(source, /(?:arguments|it)\["haptic"\] as\? (?:Boolean|NSNumber)/)
    assert.match(source, /["\.]warning/)
    assert.match(source, /assets\/sfx\//)
  }
  assert.match(ios, /CFBooleanGetTypeID/)
})

test('native feedback respects system delivery and foreground lifecycle', () => {
  const activity = read(androidDir + 'MainActivity.kt')
  const android = read(androidDir + 'GameFeedback.kt')
  const ios = read('ios/Runner/AppDelegate.swift').split('private final class GameFeedback')[1]
  assert.ok(ios, 'Missing iOS feedback bridge')
  assert.match(activity, /fun onPause\(\)[\s\S]*?feedback\?\.pause\(\)/)
  assert.match(activity, /fun cleanUpFlutterEngine[\s\S]*?feedback\?\.close\(\)/)
  assert.match(android, /if \(!resumed\)/)
  assert.match(android, /RINGER_MODE_NORMAL/)
  assert.match(android, /INTERRUPTION_FILTER_ALL/)
  assert.match(android, /USAGE_ASSISTANCE_SONIFICATION/)
  assert.match(android, /performHapticFeedback/)
  assert.match(android, /pool\.stop\(/)
  assert.match(android, /pool\.release\(/)
  assert.doesNotMatch(android, /requestAudioFocus|FLAG_IGNORE_|Vibrator|SpeechRecognizer/)
  assert.match(ios, /applicationState == \.active/)
  assert.match(ios, /willResignActiveNotification/)
  assert.match(ios, /AudioServicesPlaySystemSound/)
  assert.match(ios, /AudioServicesDisposeSystemSoundID/)
  assert.match(ios, /UINotificationFeedbackGenerator/)
  assert.doesNotMatch(ios, /AVAudioSession|AVAudioEngine|AudioServicesPlayAlertSound/)
})

test('only the five named sound effects are packaged and the real content check accepts them', () => {
  const paths = cues.filter((cue) => cue !== 'warning').map((cue) => cue + '.wav').sort()
  assert.deepEqual(readdirSync(new URL('assets/sfx/', root)).sort(), paths)
  const listed = read('pubspec.yaml').match(/assets\/sfx\/[^\s]+/g)?.sort()
  assert.deepEqual(listed, paths.map((path) => 'assets/sfx/' + path))
})

test('content checker rejects unlisted files and extra Flutter declarations', (t) => {
  const fixture = mkdtempSync(join(tmpdir(), 'party-battle-feedback-'))
  t.after(() => rmSync(fixture, { recursive: true, force: true }))
  mkdirSync(join(fixture, 'tool'))
  for (const path of ['content', 'editorial', 'assets/sfx', 'pubspec.yaml', 'tool/content.mjs', 'tool/numeric.mjs', 'tool/rank.mjs']) {
    cpSync(new URL(path, root), join(fixture, path), { recursive: true })
  }
  const check = () => spawnSync(process.execPath, ['tool/content.mjs', '--check'], {
    cwd: fixture,
    encoding: 'utf8',
  })
  const baseline = check()
  assert.equal(baseline.status, 0, baseline.stderr)

  const extra = join(fixture, 'assets', 'sfx', 'warning.wav')
  writeFileSync(extra, '')
  const unexpectedFile = check()
  assert.equal(unexpectedFile.status, 1)
  assert.match(unexpectedFile.stderr, /Unexpected sound-effect asset/)
  rmSync(extra)

  writeFileSync(join(fixture, 'pubspec.yaml'), read('pubspec.yaml') + '    - assets/sfx/\n')
  const unexpectedDeclaration = check()
  assert.equal(unexpectedDeclaration.status, 1)
  assert.match(unexpectedDeclaration.stderr, /Unexpected Flutter asset/)
})

test('both platforms expose the keep-screen-on channel used by Dart', () => {
  const dart = read('lib/awake.dart')
  const android = read(androidDir + 'MainActivity.kt')
  const ios = read('ios/Runner/AppDelegate.swift')
  for (const source of [dart, android, ios]) {
    assert.match(source, /party_battle\/screen/)
    assert.match(source, /keepOn/)
  }
  assert.match(android, /addFlags\(WindowManager\.LayoutParams\.FLAG_KEEP_SCREEN_ON\)/)
  assert.match(android, /clearFlags\(WindowManager\.LayoutParams\.FLAG_KEEP_SCREEN_ON\)/)
  assert.match(ios, /isIdleTimerDisabled = on/)
})
