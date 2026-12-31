import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const read = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8')
const kotlin = 'android/app/src/main/kotlin/gr/partybattle/party_battle/'
const activity = read(kotlin + 'MainActivity.kt')
const manifest = read('android/app/src/main/AndroidManifest.xml')
const gradle = read('android/app/build.gradle.kts')
const capture = read(kotlin + 'JudgeCapture.kt')
const model = read(kotlin + 'PartyWhisper.kt')

test('Android packages the offline model and native library at minSdk 29', () => {
  for (const setting of [
    'minSdk = 29',
    'assets.srcDir("../../.whisper/assets")',
    'file("../../native/CMakeLists.txt")',
    'version = "3.22.1"',
    'noCompress += "bin"',
    'targets += "party_whisper"',
  ]) {
    assert.ok(gradle.includes(setting), setting)
  }
  assert.ok(model.includes('System.loadLibrary("party_whisper")'))
})

test('the judge uses private PCM capture and the bundled model', () => {
  assert.doesNotMatch(activity + manifest + capture + model, /android\.speech|SpeechRecognizer|RecognitionService/)
  assert.match(manifest, /android\.permission\.RECORD_AUDIO/)
  assert.match(capture, /SAMPLE_RATE = 16000/)
  assert.match(capture, /CHANNEL_IN_MONO/)
  assert.match(capture, /ENCODING_PCM_16BIT/)
  assert.match(capture, /MediaRecorder\.AudioSource\.VOICE_RECOGNITION/)
  assert.match(capture, /READ_NON_BLOCKING/)
  assert.match(capture, /config\.isClientSilenced/)
  assert.match(model, /context\.noBackupFilesDir/)
  assert.match(model, /context\.assets\.open\(name\)/)
  assert.match(model, /ggml-small-q5_1\.bin/)
  assert.match(model, /ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb/)
  assert.match(model, /verifiedModel\(context, VAD_MODEL_NAME, VAD_MODEL_SHA256\)[\s\S]*?prepare\(model\.absolutePath\)/)
  assert.match(model, /if \(!matches\(digest, expected\)\)[\s\S]*?Os\.rename\(/)
  assert.match(model, /@Keep\s+internal object PartyWhisper/)
  assert.doesNotMatch(model + capture, /https?:|URLConnection|Log\./)
})

test('the judge retains the channel contract and terminates private capture', () => {
  for (const method of ['party_battle/judge', 'uptime', 'start', 'renew', 'stop', 'text', 'ended']) {
    assert.ok(activity.includes('"' + method + '"'), method)
  }
  assert.match(activity, /"text", mapOf\("id" to session\.id, "text" to text, "segment" to true\)/)
  assert.match(activity, /session\.capture\?\.close\(\)/)
  assert.match(activity, /PartyWhisper\.stop\(session\.generation\)/)
  assert.match(activity, /override fun onPause\(\)[\s\S]*?let\(::finish\)/)
  assert.match(activity, /override fun onStop\(\)[\s\S]*?let\(::finish\)/)
  assert.match(activity, /session\.capture\?\.deadline = deadline/)
  assert.match(capture, /SystemClock\.elapsedRealtime\(\) >= deadline/)
  assert.match(capture, /recorder\.stop\(\)/)
  assert.match(capture, /recorder\.release\(\)/)
  const jni = read('native/android_jni.cpp')
  for (const method of ['prepare', 'begin', 'feed', 'poll', 'stop']) {
    assert.ok(jni.includes('PartyWhisper_' + method), method)
    assert.ok(jni.includes('pb_' + method + '('), method)
  }
})
