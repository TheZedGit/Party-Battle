// Party Battle • original UI effects. Each voice is a transient or a continuous
// pitch sweep. No input audio, samples, music, or external dependencies.
export const durations = { correct: 240, wrong: 250, timeout: 430, power: 360, reward: 510 }
const rate = 44100
export function render(cue) {
  const size = Math.round(durations[cue] * rate / 1000)
  const data = Buffer.alloc(44 + size * 2)
  data.write('RIFF', 0)
  data.writeUInt32LE(data.length - 8, 4)
  data.write('WAVEfmt ', 8)
  data.writeUInt32LE(16, 16)
  data.writeUInt16LE(1, 20)
  data.writeUInt16LE(1, 22)
  data.writeUInt32LE(rate, 24)
  data.writeUInt32LE(rate * 2, 28)
  data.writeUInt16LE(2, 32)
  data.writeUInt16LE(16, 34)
  data.write('data', 36)
  data.writeUInt32LE(size * 2, 40)
  let seed = 1559
  let air = 0
  for (let i = 0; i < size; i++) {
    const t = i / rate
    const tau = 2 * Math.PI
    const sine = cycles => Math.sin(tau * cycles)
    const env = (attack, decay) => (1 - Math.exp(-t / attack)) * Math.exp(-t / decay)
    const sweep = (a, b, d) => b * t + (a - b) * d * (1 - Math.exp(-t / d))
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0
    air = 0.78 * air + 0.22 * (seed / 2147483648 - 1)
    let signal
    switch (cue) {
      case 'correct': { // light glass pop
        const phase = sweep(510, 1180, 0.021)
        signal = env(0.002, 0.054) * (0.46 * sine(phase) + 0.105 * sine(2.07 * phase))
        break
      }
      case 'wrong': { // muted spring
        const phase = sweep(395, 148, 0.056)
        signal = env(0.003, 0.079) * (0.4 * sine(phase) + 0.19 * sine(2 * phase) + 0.115 * sine(3 * phase))
        break
      }
      case 'timeout': { // buzzer with a decaying flutter
        const phase = sweep(485, 335, 0.23)
        signal = env(0.004, 0.22) * (0.64 + 0.36 * sine(6.7 * t)) *
          (0.42 * sine(phase) + 0.16 * sine(3 * phase) + 0.06 * sine(5 * phase))
        break
      }
      case 'power': { // rising, filtered rush
        const phase = 180 * t + 1250 * t * t
        signal = 0.68 * env(0.05, 0.15) * (0.78 * sine(phase + 0.14 * sine(24 * t)) + 0.32 * sine(1.98 * phase) + 0.7 * air)
        break
      }
      case 'reward': { // metallic shimmer with inharmonic resonance
        signal = env(0.003, 0.133) * (0.28 * sine(855 * t) + 0.16 * sine(862 * t) +
          0.17 * sine(1631 * t) + 0.085 * sine(2405 * t)) + env(0.001, 0.035) * air * 0.15
        break
      }
      default: throw new Error('Unknown effect')
    }
    const fade = Math.min(1, (size - 1 - i) / (rate * 0.026))
    data.writeInt16LE(Math.round(32767 * signal * fade), 44 + 2 * i)
  }
  return data
}

if (process.argv[2] === '--write' && import.meta.url === (await import('node:url')).pathToFileURL(process.argv[1]).href) {
  const { mkdirSync, writeFileSync } = await import('node:fs')
  const dir = new URL('../assets/sfx/', import.meta.url)
  mkdirSync(dir, { recursive: true })
  for (const cue of Object.keys(durations)) {
    writeFileSync(new URL(cue + '.wav', dir), render(cue))
  }
}
