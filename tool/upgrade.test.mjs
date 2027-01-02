import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { X509Certificate } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import test from 'node:test';
import { rootCertificates } from 'node:tls';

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
      OLDER_TAG: 'android-42',
      NEWER_TAG: 'v0.5.0',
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

test('downloads both tagged release assets with explicit repository', () => {
  const result = run('Download release APKs', { GH_REPO: 'owner/repo' }, downloadFixture);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /release download android-42 --repo owner\/repo --pattern Party-Battle\.apk --output \/tmp\/older\.apk/);
  assert.match(result.stdout, /release download v0\.5\.0 --repo owner\/repo --pattern Party-Battle\.apk --output \/tmp\/newer\.apk/);
});

test('rejects invalid release tags before requesting release assets', () => {
  for (const [older, newer] of [['', 'v0.5.0'], ['79', 'v0.5.0'], ['android-0', 'v0.5.0'], ['android-079', 'v0.5.0'],
    ['v0.5', 'v0.6.0'], ['v0.5.0', 'v0.5.0'], ['v0.5.0', '--clobber'], ['android-79', '$(echo injected)']]) {
    const result = run('Download release APKs', { OLDER_TAG: older, NEWER_TAG: newer }, downloadFixture);
    assert.equal(result.status, 1, `Accepted ${older}, ${newer}: ${result.stderr}`);
    assert.doesNotMatch(result.stdout, /release download/);
  }
});

const metadataFixture = `
GITHUB_ENV=$(mktemp)
trap 'cat "$GITHUB_ENV"; rm -f "$GITHUB_ENV"' EXIT
apksigner() {
  [[ $1 == verify && $2 == --print-certs-pem ]] || return 99
  [[ \${BAD_SIGNATURE:-0} == 0 ]] || return 1
  printf 'Certificate metadata in a different format: irrelevant\\n'
  printf '%s\\n' "\${FIXTURE_CERT-$SIGNER_PEM}"
  if [[ \${EXTRA_SIGNER:-0} == 1 ]]; then
    printf '%s\\n' "$SIGNER_PEM"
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

test('requires both APKs to carry the pinned signer, the package and a rising version code', () => {
  const certificate = new X509Certificate(rootCertificates[0]);
  const pin = certificate.fingerprint256.toLowerCase().replaceAll(':', '');
  const signer = { CERT_PIN: pin, SIGNER_PEM: certificate.toString() };
  const supported = run('Verify APK provenance and metadata', signer, metadataFixture);
  assert.equal(supported.status, 0, supported.stderr);
  assert.match(supported.stdout, /^OLDER=42\nNEWER=43$/m);
  for (const env of [{ CERT_PIN: 'b'.repeat(64) }, { FIXTURE_CERT: '' },
    { FIXTURE_CERT: '-----BEGIN CERTIFICATE-----\ninvalid\n-----END CERTIFICATE-----' },
    { EXTRA_SIGNER: '1' }, { BAD_SIGNATURE: '1' },
    { FIXTURE_PACKAGE: 'gr.wrong.app' }, { FIXTURE_VERSION: '42' }, { FIXTURE_VERSION: '41' }, { FIXTURE_VERSION: 'x' }]) {
    const result = run('Verify APK provenance and metadata', { ...signer, ...env }, metadataFixture);
    assert.equal(result.status, 1, `Accepted ${JSON.stringify(env)}: ${result.stderr}`);
  }
});

test('emulator boot installs platform-tools and makes the SDK adb available', () => {
  const script = stepScript('Boot the Android 35 emulator');
  assert.match(script, /sdkmanager" emulator platform-tools "\$image"/);
  assert.match(script, /export PATH="\$ANDROID_HOME\/platform-tools:\$PATH"[\s\S]*adb shell getprop sys.boot_completed/);
  assert.match(script, /export ANDROID_AVD_HOME="\$RUNNER_TEMP\/avd"\s+mkdir -p "\$ANDROID_AVD_HOME"/);
  assert.match(script, /create avd --force[\s\S]*--device pixel_5 --path "\$ANDROID_AVD_HOME\/\$avd\.avd" <<<no/);
  assert.match(script, /\[\[ -s "\$directory\/\$avd\.ini" \]\]; then\s+export ANDROID_AVD_HOME="\$directory"/);
  assert.match(script, /"\$emulator" -list-avds[\s\S]*nohup "\$emulator" -avd "\$avd"[\s\S]*-gpu swiftshader\s/);
  assert.match(script, /kill -0 "\$emulator_pid"[\s\S]*exit 1[\s\S]*getprop sys.boot_completed/);
  const result = spawnSync(bash, ['--noprofile', '--norc', '-n'], {
    input: script,
    encoding: 'utf8',
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
});

const emulatorFixture = `
sleep() { if [[ $1 == 1 ]]; then retry_waited=1; fi; }
timeout() { shift; "$@"; }
python3() { command "\${UPGRADE_TEST_PYTHON:-python3}" "$@"; }
ui_xml() {
  printf '<?xml version="1.0"?><hierarchy><node package="gr.partybattle.app" scrollable="true" bounds="[0,0][300,600]">%s</node></hierarchy>UI hierchary dumped to: /dev/tty\\n' "$1"
}
ui_button() {
  printf '<node package="gr.partybattle.app" clickable="true" enabled="true" bounds="[0,%s][100,%s]"><node package="gr.partybattle.app" content-desc="%s" bounds="[0,%s][100,%s]" /></node>' "$1" "$(($1 + 20))" "$2" "$1" "$(($1 + 20))"
}
adb() {
  [[ $PATH == "$ANDROID_HOME/platform-tools:"* ]] || return 98
  case "$*" in
    "install /tmp/older.apk") version=42; saved=0; scrolled=0; retry_waited=0; printf 'installed older\\n' ;;
    "install -r /tmp/newer.apk")
      [[ $version == 42 && $saved == 1 && $screen == resume ]] || return 99
      version=43
      if [[ \${LOSE_SAVE:-0} == 1 ]]; then saved=0; fi
      printf 'upgraded newer\\n' ;;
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
      launched=1
      if [[ $version == 42 && \${LOSE_OLD_SAVE:-0} == 1 ]]; then saved=0; fi
      if [[ $saved == 1 ]]; then screen=resume; else screen=gallery; fi
      printf 'Events injected: 1 (%s)\\n' "$screen" ;;
    "shell pidof gr.partybattle.app")
      [[ $launched == 1 && \${CRASH_VERSION:-0} != "$version" ]] || return 1
      printf '1234\\n' ;;
    "exec-out uiautomator dump /dev/tty")
      case "$screen" in
        gallery)
          if [[ $retry_waited == 0 ]]; then
            printf '<hierarchy><invalid></hierarchy>\\n'
          elif [[ $scrolled == 0 ]]; then
            ui_xml '<node package="other.app" text="Rapid Quiz" clickable="true" enabled="true" bounds="[0,10][100,30]" />'
          else
            ui_xml '<node package="gr.partybattle.app" content-desc="Rapid Quiz Γρήγορες ερωτήσεις και κοινό buzzer." clickable="true" enabled="true" bounds="[0,10][100,30]" />'
          fi ;;
        setup) ui_xml "$(ui_button 30 'Συνέχεια παρτίδας')$(ui_button 40 'Συνέχεια')" ;;
        roster) ui_xml "$(ui_button 60 'Έναρξη παρτίδας')" ;;
        resume) ui_xml "$(ui_button 80 'Συνέχεια παρτίδας')" ;;
        handoff)
          title='Rapid Quiz'
          if [[ $version == 43 && \${WRONG_GAME:-0} == 1 ]]; then title='Rank It'; fi
          ui_xml "<node package=\\"gr.partybattle.app\\" text=\\"$title\\" bounds=\\"[0,0][100,30]\\" />$(ui_button 100 'Έτοιμοι')<node package=\\"other.app\\" text=\\"outside app\\" bounds=\\"[0,0][100,30]\\" /><node package=\\"gr.partybattle.app\\" class=\\"android.widget.EditText\\" text=\\"editable text\\" bounds=\\"[0,0][100,30]\\" /><node package=\\"gr.partybattle.app\\" password=\\"true\\" text=\\"password text\\" bounds=\\"[0,0][100,30]\\" />" ;;
        ready) ui_xml "$(ui_button 120 'Έναρξη')" ;;
        *) return 99 ;;
      esac ;;
    "shell input swipe 150 480 150 180 350") [[ $screen == gallery ]] || return 99; scrolled=1 ;;
    "shell input tap 50 20") [[ $screen == gallery && $scrolled == 1 ]] || return 99; screen=setup ;;
    "shell input tap 50 50") [[ $screen == setup ]] || return 99; screen=roster ;;
    "shell input tap 50 70") [[ $screen == roster ]] || return 99; screen=handoff; saved=1; printf 'Saved Rapid Quiz\\n' ;;
    "shell input tap 50 90") [[ $screen == resume && $version == 43 ]] || return 99; screen=handoff; printf 'Resumed Rapid Quiz\\n' ;;
    "shell input tap 50 110") [[ $screen == handoff && $version == 43 ]] || return 99; screen=ready; printf 'Rapid Quiz ready\\n' ;;
    *) return 99 ;;
  esac
}
`;

test('creates a save, cold-launches, upgrades with the same UID, and resumes the saved game', () => {
  const result = run('Test the Android upgrade', {}, emulatorFixture);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /installed older[\s\S]*Saved Rapid Quiz[\s\S]*Events injected: 1 \(resume\)[\s\S]*upgraded newer[\s\S]*Events injected: 1 \(resume\)[\s\S]*Resumed Rapid Quiz[\s\S]*Rapid Quiz ready/);
});

test('fails when either APK loses the save or the upgrade resumes a different game', () => {
  for (const [env, message] of [
    [{ LOSE_OLD_SAVE: '1' }, /Could not see 'Συνέχεια παρτίδας'/],
    [{ LOSE_SAVE: '1' }, /Could not tap 'Συνέχεια παρτίδας'/],
    [{ WRONG_GAME: '1' }, /Could not see 'Rapid Quiz'/],
  ]) {
    const result = run('Test the Android upgrade', env, emulatorFixture);
    assert.equal(result.status, 1, `Accepted ${JSON.stringify(env)}: ${result.stderr}`);
    assert.match(result.stderr, message);
    if (env.WRONG_GAME) {
      assert.match(result.stderr, /^  Rank It$/m);
      assert.doesNotMatch(result.stderr, /outside app|editable text|password text|<hierarchy/);
    }
  }
});

test('fails on UID changes, unexpected installed versions or a failed launch', () => {
  for (const env of [{ CHANGE_UID: '1' }, { WRONG_VERSION: '41' }, { CRASH_VERSION: '42' }, { CRASH_VERSION: '43' }]) {
    const result = run('Test the Android upgrade', env, emulatorFixture);
    assert.equal(result.status, 1, result.stderr);
  }
});
