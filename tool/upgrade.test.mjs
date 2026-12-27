import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import test from 'node:test';

const gitBash = 'C:/Program Files/Git/bin/bash.exe';
const bash = process.env.UPGRADE_TEST_BASH ??
  (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
const workflow = readFileSync(new URL('../.github/workflows/upgrade.yml', import.meta.url), 'utf8')
  .replaceAll('\r\n', '\n');

function stepScript(name) {
  const step = workflow.split('      - name: ').find(block => block.startsWith(name + '\n'));
  assert.ok(step, `Missing workflow step: ${name}`);
  const script = step.split('        run: |\n')[1];
  assert.ok(script, `Missing script: ${name}`);
  return script.split('\n').map(line => line.slice(10)).join('\n');
}

function run(name, env, fixture = '') {
  const result = spawnSync(bash, ['--noprofile', '--norc', '-s'], {
    env: {
      ...process.env,
      ANDROID_HOME: '/tmp/sdk',
      RUNNER_TEMP: '/tmp',
      OLDER: '42',
      NEWER: '43',
      APP_ID: 'gr.partybattle.app',
      ...env,
    },
    input: fixture + '\n' + stepScript(name),
    encoding: 'utf8',
  });
  assert.ifError(result.error);
  return result;
}

const downloadFixture = 'gh() { printf "%s\\n" "$*"; }';

test('downloads both run-number release assets with explicit repository', () => {
  const result = run('Download release APKs', { GH_REPO: 'owner/repo' }, downloadFixture);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /release download android-42 --repo owner\/repo --pattern Party-Battle\.apk --output \/tmp\/older\.apk/);
  assert.match(result.stdout, /release download android-43 --repo owner\/repo --pattern Party-Battle\.apk --output \/tmp\/newer\.apk/);
});

test('rejects invalid Android version codes before requesting release assets', () => {
  for (const [older, newer] of [['0', '2'], ['1', '1'], ['3', '2'], ['1.5', '2'], ['-1', '2'],
    ['01', '2'], ['1', '2100000001'], ['1', '99999999999999999999'], ['1', '$(echo injected)']]) {
    const result = run('Download release APKs', { OLDER: older, NEWER: newer }, downloadFixture);
    assert.equal(result.status, 1, `Accepted ${older}, ${newer}: ${result.stderr}`);
    assert.doesNotMatch(result.stdout, /release download/);
  }
});

const metadataFixture = `
apksigner() {
  [[ \${BAD_SIGNATURE:-0} == 0 ]] || return 1
  printf 'Signer #1 certificate SHA-256 digest: %s\\n' "\${FIXTURE_CERT:-$CERT_PIN}"
  if [[ \${EXTRA_SIGNER:-0} == 1 ]]; then
    printf 'Signer #2 certificate SHA-256 digest: %s\\n' 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
  fi
}
aapt2() {
  case "$*" in
    *older.apk) printf "package: name='gr.partybattle.app' versionCode='42' versionName='1.0'\\n" ;;
    *newer.apk) printf "package: name='%s' versionCode='%s' versionName='1.0'\\n" "\${FIXTURE_PACKAGE:-gr.partybattle.app}" "\${FIXTURE_VERSION:-43}" ;;
    *) return 99 ;;
  esac
}
`;

test('requires both APKs to carry the pinned signer, package and expected version', () => {
  const pin = 'a'.repeat(64);
  const supported = run('Verify APK provenance and metadata', { CERT_PIN: pin }, metadataFixture);
  assert.equal(supported.status, 0, supported.stderr);
  for (const env of [{ FIXTURE_CERT: 'wrong' }, { EXTRA_SIGNER: '1' }, { BAD_SIGNATURE: '1' },
    { FIXTURE_PACKAGE: 'gr.wrong.app' }, { FIXTURE_VERSION: '44' }]) {
    const result = run('Verify APK provenance and metadata', { CERT_PIN: pin, ...env }, metadataFixture);
    assert.equal(result.status, 1, `Accepted ${JSON.stringify(env)}: ${result.stderr}`);
  }
});

test('emulator boot step parses as Bash', () => {
  const result = spawnSync(bash, ['--noprofile', '--norc', '-n'], {
    input: stepScript('Boot the Android 35 emulator'),
    encoding: 'utf8',
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
});

const emulatorFixture = `
sleep() { :; }
adb() {
  case "$*" in
    "install /tmp/older.apk") version=42; printf 'installed older\\n' ;;
    "install -r /tmp/newer.apk") [[ $version == 42 ]] || return 99; version=43; printf 'upgraded newer\\n' ;;
    "shell pm list packages -U gr.partybattle.app")
      if [[ $version == 43 && \${CHANGE_UID:-0} == 1 ]]; then
        printf 'package:gr.partybattle.app uid:10002\\n'
      else
        printf 'package:gr.partybattle.app uid:10001\\n'
      fi ;;
    "shell dumpsys package gr.partybattle.app")
      printf '    versionCode=%s minSdk=29 targetSdk=35\\n' "\${WRONG_VERSION:-$version}" ;;
    "shell am force-stop gr.partybattle.app") launched=0 ;;
    "shell monkey -p gr.partybattle.app -c android.intent.category.LAUNCHER 1")
      launched=1; printf 'Events injected: 1\\n' ;;
    "shell pidof gr.partybattle.app")
      [[ $launched == 1 && \${CRASH_VERSION:-0} != "$version" ]] || return 1
      printf '1234\\n' ;;
    *) return 99 ;;
  esac
}
`;

test('installs, launches and then upgrades with the same UID', () => {
  const result = run('Test the Android upgrade', {}, emulatorFixture);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /installed older[\s\S]*Events injected: 1[\s\S]*upgraded newer[\s\S]*Events injected: 1/);
});

test('fails on UID changes, unexpected installed versions or a failed launch', () => {
  for (const env of [{ CHANGE_UID: '1' }, { WRONG_VERSION: '41' }, { CRASH_VERSION: '42' }, { CRASH_VERSION: '43' }]) {
    const result = run('Test the Android upgrade', env, emulatorFixture);
    assert.equal(result.status, 1, result.stderr);
  }
});
