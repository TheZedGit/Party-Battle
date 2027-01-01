import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash, X509Certificate } from 'node:crypto';
import { mkdtempSync, readFileSync, rmdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';

const workflow = readFileSync(new URL('../.github/workflows/mobile.yml', import.meta.url), 'utf8');

function job(id) {
  const body = workflow.match(new RegExp(`^  ${id}:\\r?\\n((?: {4}[^\\n]*\\n|\\r?\\n)+)`, 'm'));
  assert.ok(body, `Missing ${id} job`);
  return body[1];
}

function condition(body) {
  return body.match(/^ {4}if: ([^\r\n]+)/m)?.[1];
}

test('Android CI retains its checks and uploads one unsigned APK', () => {
  const build = job('android');
  for (const command of ['tool/content.test.mjs', 'tool/release.test.mjs', 'node tool/content.mjs --check',
    'flutter analyze --no-pub', 'flutter test --no-pub', 'flutter build apk --release --build-number=']) {
    assert.ok(build.includes(command), command);
  }
  assert.match(build, /flutter-apk\/\*release\*\.apk/);
  assert.ok(build.includes('${#apks[@]} == 1'));
  assert.match(build, /name: Party-Battle-unsigned\r?\n\s+path: unsigned\.apk/);
  assert.doesNotMatch(build, /secrets\.|contents: write/);
});

test('mobile builds pin setup actions and verify Flutter before adding it to PATH', () => {
  const android = job('android');
  assert.match(android, /actions\/setup-node@49933ea5288caeca8642d1e84afbd3f7d6820020/);
  assert.match(android, /actions\/setup-java@cf277c60eb25467037889841efdb72551f06f6c3/);
  for (const build of [android, job('ios')]) {
    const install = build.match(/- name: Install Flutter\r?\n((?: {8}[^\n]*\n)+)/)?.[1];
    assert.ok(install);
    assert.match(install, /git clone --depth 1 --branch 3\.50\.4/);
    assert.match(install, /if \[\[ "\$\(git -C "\$RUNNER_TEMP\/flutter" rev-parse HEAD\)" != fd84ba6db81a704a5cc59ea539c3ecc244c930b3 \]\]; then\r?\n[^\n]+\n\s+exit 1\r?\n\s+fi\r?\n\s+echo "\$RUNNER_TEMP\/flutter\/bin" >> "\$GITHUB_PATH"/);
  }
});

test('only the isolated signing job on main can read the Android signing secrets', () => {
  const sign = job('sign_android');
  assert.equal(condition(sign),
    "github.ref == 'refs/heads/main' && (github.event_name == 'push' || inputs.release)");
  assert.match(sign, /needs: android/);
  assert.match(sign, /environment: android-signing/);
  assert.match(sign, /contents: read/);
  assert.doesNotMatch(sign, /actions\/checkout|flutter |gh release/);
  assert.match(sign, /artifact-ids: \$\{\{ needs\.android\.outputs\.unsigned_artifact_id \}\}/);
  assert.match(sign, /umask 077/);
  assert.match(sign, /trap .* EXIT/);
  assert.match(sign, /--ks-key-alias partybattle/);
  assert.match(sign, /--ks-pass env:KS_PASSWORD/);
  assert.match(sign, /--key-pass env:KS_PASSWORD/);
  assert.match(sign, /apksigner" verify --print-certs-pem/);
  assert.match(sign, /CERT_PIN/);
  assert.match(sign, /gr\.partybattle\.app/);
  assert.match(sign, /versionCode/);
  assert.match(sign, /versionName/);
  assert.match(sign, /sha256sum Party-Battle\.apk > Party-Battle\.apk\.sha256/);
  assert.match(sign, /name: Party-Battle-Android/);
  assert.equal(workflow.match(/secrets\.ANDROID_KEYSTORE_/g)?.length, 2);
});

test('publication uses only the signed artifacts and serializes immutable releases requested on main', () => {
  const publish = job('publish_android');
  assert.equal(condition(publish),
    "github.event_name == 'workflow_dispatch' && github.ref == 'refs/heads/main' && inputs.release");
  assert.match(workflow, /workflow_dispatch:\r?\n {4}inputs:\r?\n {6}release:\r?\n(?: {8}[^\n]*\n)*? {8}type: boolean\r?\n {8}default: false/);
  assert.match(publish, /needs: sign_android/);
  assert.match(publish, /artifact-ids: \$\{\{ needs\.sign_android\.outputs\.signed_artifact_id \}\}/);
  assert.match(publish, /contents: write/);
  assert.match(publish, /queue: max/);
  assert.equal(workflow.match(/contents: write/g)?.length, 1);
  assert.doesNotMatch(publish, /actions\/checkout|Party-Battle-unsigned|unsigned\.apk|ANDROID_KEYSTORE_|--clobber/);
  assert.match(publish, /sha256sum --check Party-Battle\.apk\.sha256/);
  assert.match(publish, /gh api --paginate/);
  assert.match(publish, /release_number >= GITHUB_RUN_NUMBER/);
  assert.match(publish, /git\/matching-refs\/tags/);
  assert.match(publish, /tag="android-\$GITHUB_RUN_NUMBER"/);
  assert.match(publish, /gh release create "\$tag" Party-Battle\.apk Party-Battle\.apk\.sha256/);
  assert.match(publish, /--target "\$GITHUB_SHA" --latest/);
  assert.match(publish, /Εγκατάσταση/);
  assert.match(publish, /Ενημέρωση/);
});

test('iOS remains a manually dispatched unsigned build with simulator recovery coverage', () => {
  const ios = job('ios');
  assert.match(ios, /if: github\.event_name == 'workflow_dispatch'/);
  assert.match(ios, /flutter build ios --release --no-codesign/);
  assert.match(ios, /integration_test\/mobile_recovery_test\.dart/);
  assert.match(ios, /reverse=True/);
  assert.match(ios, /set -euo pipefail\s+xcrun simctl getenv/);
  assert.match(ios, /python3 tool\/ios_simulator_test\.py "\$DEVICE" integration_test\/mobile_recovery_test\.dart/);
  assert.match(readFileSync('tool/ios_simulator_test.py', 'utf8'), /"flutter", "test", "-d", device, test, "--reporter", "expanded", "-v"/);
});

function findBash() {
  const bashCandidates = process.platform === 'win32'
    ? ['C:/Program Files/Git/bin/bash.exe', 'bash'] : ['bash'];
  return bashCandidates.find((candidate) => spawnSync(candidate, ['--version']).status === 0);
}

test('signing verifies the DER fingerprint and rejects ambiguous or invalid signatures', (context) => {
  const bash = findBash();
  if (!bash && process.platform === 'win32') {
    context.skip('Git Bash is unavailable');
    return;
  }
  assert.ok(bash);
  const shell = ['--noprofile', '--norc', '-e', '-o', 'pipefail', '-s'];
  const generated = spawnSync(bash, shell, {
    encoding: 'utf8',
    input: 'openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=PartyBattleFixture -days 1 -keyout /dev/null\n',
    env: { ...process.env, MSYS2_ARG_CONV_EXCL: '/CN=' },
  });
  assert.equal(generated.status, 0, generated.stderr);
  const pem = new X509Certificate(generated.stdout).toString();
  const pin = createHash('sha256').update(new X509Certificate(pem).raw).digest('hex');
  const verify = job('sign_android').match(/^ {10}(signer_pem=[\s\S]+?)^ {10}badging=/m)?.[1];
  assert.ok(verify);
  const fixture = `
build_tools=.
function ./apksigner {
  [[ "$*" == "verify --print-certs-pem Party-Battle.apk" ]] || return 9
  printf 'Informational output in any locale\\n%s' "$FIXTURE_PEM"
  return "$FIXTURE_EXIT"
}
`;
  const execute = (certificate, expectedPin, exitCode = '0') => {
    const result = spawnSync(bash, shell, {
      input: fixture + 'signer_pem=' + verify.replace(/^ {10}/gm, '').replaceAll('\r\n', '\n'),
      encoding: 'utf8',
      env: {
        ...process.env, FIXTURE_PEM: certificate, FIXTURE_EXIT: exitCode,
        CERT_PIN: expectedPin, KS_PASSWORD: 'fixture-secret-must-stay-private',
      },
    });
    assert.doesNotMatch(result.stdout + result.stderr, /fixture-secret-must-stay-private/);
    return result;
  };
  const valid = execute(pem, pin);
  assert.equal(valid.status, 0, valid.stderr);
  const duplicate = execute(pem + pem, pin);
  assert.equal(duplicate.status, 1, duplicate.stderr);
  assert.match(duplicate.stdout, /Expected exactly one APK signing certificate/);
  const mismatch = execute(pem, '0'.repeat(64));
  assert.equal(mismatch.status, 1, mismatch.stderr);
  assert.ok(mismatch.stdout.includes(`Actual SHA-256: ${pin}`));
  const invalid = execute(pem, pin, '7');
  assert.equal(invalid.status, 7, invalid.stderr);
});

test('publication validates the assets and skips an already published higher run', (context) => {
  const bash = findBash();
  if (!bash && process.platform === 'win32') {
    context.skip('Git Bash is unavailable');
    return;
  }
  assert.ok(bash);
  const run = job('publish_android').split('        run: |')[1]
    .replace(/^ {10}/gm, '');
  const fixture = mkdtempSync(join(tmpdir(), 'party-battle-release-'));
  try {
    const apk = 'fixture APK bytes';
    const checksum = createHash('sha256').update(apk).digest('hex');
    writeFileSync(join(fixture, 'Party-Battle.apk'), apk);
    writeFileSync(join(fixture, 'Party-Battle.apk.sha256'), `${checksum}  Party-Battle.apk\n`);

    // Keep the real workflow shell and checksum tool. Replace only the GitHub CLI boundary.
    const fakeGh = `
gh() {
  case "$1 $2" in
    'api --paginate') printf '%s\\n' "$RELEASE_TAGS" ;;
    'api repos/test/repo/git/matching-refs/tags/android-19') printf '%s\\n' "$EXISTING_TAG" ;;
    'release create') printf '%s\\n' "$@"; cat ;;
    *) return 2 ;;
  esac
}
`;
    const execute = (tags, existingTag = '') => spawnSync(bash, ['--noprofile', '--norc', '-e', '-o', 'pipefail', '-s'], {
      cwd: fixture,
      encoding: 'utf8',
      input: fakeGh + run,
      env: {
        ...process.env,
        GITHUB_REPOSITORY: 'test/repo',
        GITHUB_RUN_NUMBER: '19',
        GITHUB_SHA: '0123456789abcdef0123456789abcdef01234567',
        RELEASE_TAGS: tags,
        EXISTING_TAG: existingTag,
      },
    });

    const first = execute('v100\nandroid-9\nandroid-18');
    assert.equal(first.status, 0, first.stderr);
    assert.match(first.stdout, /release\r?\ncreate\r?\nandroid-19\r?\nParty-Battle\.apk\r?\nParty-Battle\.apk\.sha256/);
    assert.match(first.stdout, /--target\r?\n0123456789abcdef0123456789abcdef01234567\r?\n--latest/);

    for (const tag of ['android-19', 'android-105']) {
      const stale = execute(`android-9\n${tag}`);
      assert.equal(stale.status, 0, stale.stderr);
      assert.match(stale.stdout, /Skipping android-19/);
      assert.doesNotMatch(stale.stdout, /release\r?\ncreate/);
    }

    const collision = execute('android-18', 'refs/tags/android-19');
    assert.equal(collision.status, 1, collision.stderr);
    assert.match(collision.stdout, /already exists/);
    assert.doesNotMatch(collision.stdout, /release\r?\ncreate/);

    writeFileSync(join(fixture, 'Party-Battle.apk'), 'modified APK');
    const corrupt = execute('android-18');
    assert.equal(corrupt.status, 1, corrupt.stderr);
    assert.match(corrupt.stdout, /Party-Battle\.apk: FAILED/);
    assert.doesNotMatch(corrupt.stdout, /release\r?\ncreate/);
  } finally {
    rmSync(join(fixture, 'Party-Battle.apk'), { force: true });
    rmSync(join(fixture, 'Party-Battle.apk.sha256'), { force: true });
    rmdirSync(fixture);
  }
});
