import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

const read = path => readFileSync(new URL(path, import.meta.url), 'utf8')
const gradle = read('../android/app/build.gradle.kts')

test('release has its own installation ID and retains the native activity namespace', () => {
  assert.match(gradle, /^\s*applicationId = "gr\.partybattle\.app"\s*$/m)
  assert.match(gradle, /^\s*namespace = "gr\.partybattle\.party_battle"\s*$/m)
  assert.match(read('../android/app/src/main/AndroidManifest.xml'), /android:name="\.MainActivity"/)
  assert.match(
    read('../android/app/src/main/kotlin/gr/partybattle/party_battle/MainActivity.kt'),
    /^package gr\.partybattle\.party_battle$/m,
  )
})

test('debug and profile have distinct installation IDs', () => {
  assert.match(gradle, /debug\s*\{\s*applicationIdSuffix = "\.debug"\s*\}/)
  assert.match(gradle, /getByName\("profile"\)\s*\{\s*applicationIdSuffix = "\.profile"\s*\}/)
})

test('release APK is left unsigned by Gradle', () => {
  assert.doesNotMatch(gradle, /\bsigningConfig\s*=/)
})

test('git ignores Android signing material at the root and below it', () => {
  const paths = ['release.jks', 'tool/release.keystore', 'tool/release.p12', 'key.properties']
  const ignored = execFileSync('git', ['check-ignore', '--no-index', ...paths], {
    cwd: fileURLToPath(new URL('../', import.meta.url)),
    encoding: 'utf8',
  }).trim().split(/\r?\n/)
  assert.deepEqual(ignored, paths)
})
