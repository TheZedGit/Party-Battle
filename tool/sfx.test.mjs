import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { durations, render } from './sfx.mjs'

test('all five bundled effects match the original short PCM render', () => {
  assert.deepEqual(Object.keys(durations).sort(), ['correct', 'power', 'reward', 'timeout', 'wrong'])
  for (const [cue, duration] of Object.entries(durations)) {
    const wave = readFileSync(new URL('../assets/sfx/' + cue + '.wav', import.meta.url))
    assert.deepEqual(wave, render(cue), cue)
    assert.equal(wave.toString('ascii', 0, 4), 'RIFF')
    assert.equal(wave.readUInt32LE(4), wave.length - 8)
    assert.equal(wave.toString('ascii', 8, 16), 'WAVEfmt ')
    assert.equal(wave.readUInt16LE(20), 1)
    assert.equal(wave.readUInt16LE(22), 1)
    assert.equal(wave.readUInt32LE(24), 44100)
    assert.equal(wave.readUInt16LE(34), 16)
    assert.equal(wave.toString('ascii', 36, 40), 'data')
    assert.equal(wave.readUInt32LE(40), wave.length - 44)
    assert.equal(wave.length, 44 + 2 * Math.round(duration * 44100 / 1000))
    assert.ok(duration > 0 && duration <= 600, cue)
    assert.equal(wave.readInt16LE(44), 0, cue)
    assert.equal(wave.readInt16LE(wave.length - 2), 0, cue)
    let peak = 0
    for (let offset = 44; offset < wave.length; offset += 2) {
      peak = Math.max(peak, Math.abs(wave.readInt16LE(offset)))
    }
    assert.ok(peak >= 1024 && peak < 30000, cue)
  }
})

test('the synthesizer rejects unsupported effects', () => {
  assert.throws(() => render('warning'))
  assert.throws(() => render('missing'))
})
