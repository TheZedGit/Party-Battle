import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { numeric, validateNumeric } from './numeric.mjs'

const root = new URL('../', import.meta.url)
const file = (name) => fileURLToPath(new URL(name, root))
const read = (name) =>
  readFileSync(file(name), 'utf8')
    .replace(/\r\n/g, '\n')
    .replace(/^\uFEFF/, '')
const hash = (text) => createHash('sha256').update(text).digest('hex')
const categories = [
  'Everyday Life',
  'Food & Drinks',
  'Animals & Nature',
  'Sports',
  'Professions',
  'Technology',
  'Gaming',
  'Science',
]
const profiles = ['Casual', 'Standard', 'Competitive']
const levels = ['Easy', 'Medium', 'Hard', 'Expert']
const games = {
  wordplay: 'Wordplay',
  head: 'Head Guess',
  actions: null,
  rush: 'Word Rush',
  quiz: 'Rapid Quiz',
  rank: 'Rank It',
}
const files = Object.keys(games)
const inputs = [
  ...files.map((f) => 'editorial/base/' + f + '.json'),
  'editorial/head.txt',
  'editorial/wordplay.txt',
  'editorial/actions.json',
  'editorial/rush.json',
  'tool/numeric.mjs',
  'editorial/knowledge.txt',
]

// This list is reviewed separately and is never rewritten by --write.
export function verifyIntake(registry) {
  assert.deepEqual(Object.keys(registry).sort(), [...inputs].sort())
  for (const path of inputs) {
    const entry = registry[path]
    assert.equal(
      entry.source,
      path.startsWith('editorial/base/') ? 'PB-original-01' : 'PB-original-02',
    )
    assert.equal(entry.origin, 'project-original')
    assert.equal(
      entry.sha256,
      hash(read(path)),
      'Review changed input: ' + path,
    )
  }
}
const norm = (s) =>
  s
    .trim()
    .toLowerCase()
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replaceAll('ς', 'σ')
    .replace(/\s+/g, ' ')
const text = (s) =>
  assert(
    typeof s === 'string' &&
      s.trim() &&
      !/https?:\/\/|www\.|[\u0000-\u0009\u200b\u202a-\u202e]/iu.test(s),
    String(s),
  )
function unique(list, min = 1) {
  assert(Array.isArray(list) && list.length >= min)
  list.forEach(text)
  assert.equal(
    new Set(list.map(norm)).size,
    list.length,
    'Repeated term: ' + list.join(', '),
  )
}
function lines(name) {
  return read('editorial/' + name + '.txt')
    .trim()
    .split('\n')
    .filter(Boolean)
    .map((line) => line.split('|').map((v) => v.trim()))
}
const idFor = (prefix, s) => prefix + hash(norm(s)).slice(0, 12)
function additions() {
  const extra = numeric(categories)
  for (const [category, level, answer, ...questions] of lines('knowledge')) {
    assert.equal(questions.length, 3)
    const repeatKey = idFor('pb2-k-', answer)
    for (const [i, prompt] of questions.entries()) {
      extra.quiz.push({
        id: repeatKey + '-' + i,
        repeatKey,
        category,
        level,
        profile: profiles[i],
        prompt,
        answer,
        pattern: 'knowledge',
        aliases:
          {
            ίππος: ['άλογο'],
            τέρμα: ['εστία'],
            σουρωτήρι: ['τρυπητό'],
            ζάρι: ['ζάρια'],
          }[answer] ?? [],
        evidence: 'Συντακτικό κλειδί κοινής έννοιας · ' + answer,
      })
    }
  }
  extra.head = lines('head').flatMap(
    ([category, profile, targets, ...rest]) => {
      assert(!rest.length && profiles.includes(profile))
      return targets.split(',').map((t) => ({
        id: idFor('pb2-h-', t),
        category,
        profile,
        target: t.trim(),
        aliases: [],
        familiarity: 3 - profiles.indexOf(profile),
      }))
    },
  )
  extra.wordplay = lines('wordplay').map(
    ([category, target, words, ...rest]) => {
      const list = words.split(/\s+/)
      assert(!rest.length && list.length === 10, target)
      unique([target, ...list])
      return {
        id: idFor('pb2-w-', target),
        category,
        target,
        profiles: {
          Casual: list.slice(3),
          Standard: list.slice(1, 8),
          Competitive: list.slice(0, 7),
        },
      }
    },
  )
  for (const key of ['actions', 'rush'])
    extra[key] = JSON.parse(read('editorial/' + key + '.json'))
  return extra
}

export function build() {
  verifyIntake(JSON.parse(read('editorial/intake.json')))
  const extra = additions(),
    packs = {}
  for (const f of files) {
    const base = JSON.parse(read('editorial/base/' + f + '.json'))
    assert.equal(base.source, 'PB-original-01')
    const rows = []
    for (const [batch, source] of [
      [base.cards, 'PB-original-01'],
      [extra[f], 'PB-original-02'],
    ]) {
      for (const row of batch) {
        assert(!row.source || row.source === source)
        assert(!row.status || row.status === 'draft')
        const pilotPattern =
          f === 'quiz' && !row.pattern
            ? {
                pattern:
                  'pilot-' + row.evidence.split('=')[0].replace(/[0-9]/g, ''),
              }
            : {}
        rows.push({
          ...row,
          ...pilotPattern,
          game: row.game ?? games[f],
          source,
          version: 2,
          status: 'draft',
          origin: row.origin ?? 'Universal',
          period: row.period ?? 'Timeless',
          repeatKey: row.repeatKey ?? row.id,
        })
      }
    }
    packs[f] = {
      version: 2,
      locale: 'el',
      status: 'draft',
      ...(games[f] ? { game: games[f] } : {}),
      cards: rows,
    }
  }
  validate(packs)
  return packs
}

// Parse only the closed arithmetic grammar used by the original pilot.
function arithmetic(s) {
  assert(/^\d+(?:[*/+-]\d+)*$/.test(s), s)
  return s.match(/[+-]?\d+(?:[*/]\d+)*/g).reduce((sum, term) => {
    const [n, ...ops] = term.split(/([*/])/)
    let value = Number(n)
    for (let i = 0; i < ops.length; i += 2)
      value =
        ops[i] === '*' ? value * Number(ops[i + 1]) : value / Number(ops[i + 1])
    return sum + value
  }, 0)
}
function pilot(row) {
  if (row.answer) {
    const [expr, answer] = row.evidence.split('=')
    assert.equal(answer, row.answer)
    assert.equal(arithmetic(expr), Number(answer), row.id)
  } else {
    const major = {
      cm: 'm',
      g: 'kg',
      min: 'h',
      s: 'min',
      m: 'km',
      mL: 'L',
      λεπτά: '€',
    }[row.unit]
    for (const { label, value } of row.items) {
      const expr = label.split(' · ')[1]
      const sum = expr.split(/ (?=[+−] )/).reduce((total, part) => {
        const match = /^([+−] )?(?:(\d+) × )?(\d+(?:[.,]\d+)?) (\S+)$/.exec(
          part,
        )
        assert(match, label)
        const [, sign, times, n, unit] = match
        assert([major, row.unit].includes(unit), label)
        return (
          total +
          (sign === '− ' ? -1 : 1) *
            Number(times ?? 1) *
            Number(n.replace(',', '.')) *
            (unit === major ? row.factor : 1)
        )
      }, 0)
      assert(Math.abs(sum - value) < 1e-6, label)
    }
  }
}
const fields = {
  wordplay: 'target profiles sense',
  head: 'target aliases familiarity',
  quiz: 'level prompt answer evidence aliases',
  rank: 'level criterion direction unit asOf items evidence factor',
  rush: 'prompt validityRule examples',
  actions:
    'variant action accepted seatedAction twist twistAccepted modifier prompt validityRule examples',
}
export function validate(packs) {
  assert.deepEqual(Object.keys(packs).sort(), [...files].sort())
  const ids = new Set(),
    families = new Map()
  for (const f of files) {
    const pack = packs[f],
      terms = new Set()
    assert(
      pack.locale === 'el' &&
        pack.status === 'draft' &&
        pack.version === 2 &&
        pack.cards.length,
    )
    const allowed = new Set(
      (
        'id game category source origin period status version profile repeatKey ' +
        fields[f]
      ).split(' '),
    )
    if (f === 'quiz') allowed.add('pattern')
    for (const r of pack.cards) {
      for (const k of Object.keys(r)) assert(allowed.has(k), r.id + ' ' + k)
      assert(/^[a-z0-9-]+$/i.test(r.id) && !ids.has(r.id), r.id)
      ids.add(r.id)
      const fresh = r.id.startsWith('pb2-')
      assert.equal(r.source, fresh ? 'PB-original-02' : 'PB-original-01', r.id)
      assert(
        r.status === 'draft' &&
          r.version === 2 &&
          categories.includes(r.category),
        r.id,
      )
      assert(
        ['Universal', 'Greek', 'International'].includes(r.origin) &&
          ['Timeless', 'Before 2000', '2000s', '2010s', '2020s'].includes(
            r.period,
          ),
      )
      assert(
        f === 'actions'
          ? ['Charades', 'Ten Seconds'].includes(r.game)
          : r.game === games[f],
      )
      if (['head', 'quiz', 'rank'].includes(f) || r.profile != null)
        assert(profiles.includes(r.profile))
      text(r.repeatKey)
      const family = families.get(r.repeatKey) ?? []
      assert(
        family.every(
          (s) =>
            s.game === r.game &&
            s.category === r.category &&
            s.profile !== r.profile,
        ),
        r.id,
      )
      family.push(r)
      families.set(r.repeatKey, family)
      for (const v of Object.values(r)) {
        if (typeof v === 'string') text(v)
        if (Array.isArray(v) && v !== r.items) v.forEach(text)
      }
      if ('aliases' in r) unique(r.aliases, 0)
      if (r.target || r.action || r.prompt) {
        const term = norm(r.target ?? r.action ?? r.prompt)
        assert(!terms.has(term), 'duplicate ' + r.id + ' ' + term)
        terms.add(term)
      }
      if (f === 'wordplay') {
        text(r.target)
        assert.deepEqual(Object.keys(r.profiles).sort(), [...profiles].sort())
        for (const profile of profiles) {
          const list = r.profiles[profile]
          assert.equal(list.length, 7)
          unique([r.target, ...list])
        }
      }
      if (f === 'head') {
        text(r.target)
        assert.equal(r.familiarity, 3 - profiles.indexOf(r.profile))
      }
      if (r.game === 'Charades') {
        text(r.action)
        text(r.seatedAction)
        unique(r.accepted)
        assert(['Classic', 'Modifier', 'Plot Twist'].includes(r.variant))
        if (r.variant === 'Modifier') text(r.modifier)
        if (r.variant === 'Plot Twist') {
          text(r.twist)
          unique(r.twistAccepted)
        }
      }
      if (f === 'rush' || r.game === 'Ten Seconds') {
        text(r.prompt)
        text(r.validityRule)
        unique(r.examples, f === 'rush' ? 30 : 3)
        if (f === 'rush')
          for (const [length, min] of [
            [5, 20],
            [7, 12],
          ]) {
            const keys = r.examples
              .map((w) => norm(w).replace(/[^α-ω]/g, ''))
              .filter((w) => w.length >= length)
            assert(new Set(keys).size >= min, r.id + ' ' + length)
          }
      }
      if (f === 'rank' || f === 'quiz') {
        assert(levels.slice(0, f === 'quiz' ? 3 : 4).includes(r.level))
        text(r.evidence)
        if (f === 'rank') {
          text(r.criterion)
          text(r.unit)
          assert(['ascending', 'descending'].includes(r.direction))
          assert.equal(r.items.length, 3 + levels.indexOf(r.level))
          unique(r.items.map((i) => i.label))
          assert(
            r.items.every(
              (i) => Number.isFinite(i.value) && Object.keys(i).length === 2,
            ),
          )
          assert.equal(
            new Set(r.items.map((i) => i.value)).size,
            r.items.length,
          )
        } else {
          text(r.prompt)
          text(r.answer)
        }
        if (r.id.startsWith('pb2-k-')) {
          assert.equal(r.repeatKey, idFor('pb2-k-', r.answer))
          assert(
            r.prompt.endsWith(';') && r.evidence.endsWith(' · ' + r.answer),
          )
        } else if (fresh) validateNumeric(r)
        else pilot(r)
      }
    }
  }
  for (const rows of families.values())
    if (['Rank It', 'Rapid Quiz'].includes(rows[0].game))
      assert.equal(rows.length, 3, rows[0].id)
}

// Any allowed selection of 4–5 categories contains a tested triple.
export function coverage(packs) {
  const output = []
  const rows = Object.values(packs).flatMap((p) => p.cards)
  for (const profile of profiles)
    for (let i = 0; i < 6; i++)
      for (let j = i + 1; j < 7; j++)
        for (let k = j + 1; k < 8; k++) {
          const selected = [categories[i], categories[j], categories[k]]
          const pool = rows.filter(
            (r) =>
              selected.includes(r.category) &&
              (!r.profile || r.profile === profile),
          )
          const counts = {}
          for (const game of [
            'Wordplay',
            'Head Guess',
            'Charades',
            'Ten Seconds',
            'Word Rush',
            'Rapid Quiz',
            'Rank It',
          ]) {
            const cards = pool.filter((r) => r.game === game)
            counts[game] = new Set(cards.map((r) => r.repeatKey)).size
            assert(
              counts[game] >=
                {
                  Wordplay: 36,
                  'Head Guess': 36,
                  'Ten Seconds': 8,
                  'Word Rush': 4,
                  Charades: 6,
                  'Rapid Quiz': 23,
                  'Rank It': 8,
                }[game],
              profile + ' ' + game + ' ' + selected,
            )
            if (game === 'Charades') {
              const min = {
                Casual: [4, 2, 0],
                Standard: [2, 2, 2],
                Competitive: [0, 2, 4],
              }[profile]
              for (const [idx, v] of [
                'Classic',
                'Modifier',
                'Plot Twist',
              ].entries())
                assert(cards.filter((r) => r.variant === v).length >= min[idx])
            }
            if (['Rapid Quiz', 'Rank It'].includes(game)) {
              for (const era of ['Before 2000', '2000s', '2010s', '2020s']) {
                const universal = cards.filter(
                  (r) => r.period === era && r.origin === 'Universal',
                )
                for (const [idx, n] of (game === 'Rapid Quiz'
                  ? [12, 7, 4]
                  : [2, 2, 2, 2]
                ).entries())
                  assert(
                    universal.filter((r) => r.level === levels[idx]).length >=
                      n,
                    game + ' ' + era,
                  )
              }
            }
          }
          output.push({ profile, selected, counts })
        }
  return output
}

function run() {
  const mode = process.argv[2]
  assert(['--write', '--check'].includes(mode), 'Choose --check or --write')
  const packs = build()
  const summary = coverage(packs)
  const assets = files.map((f) => f + '.json').sort()
  if (mode === '--write') mkdirSync(file('content/el'), { recursive: true })
  const actual = readdirSync(file('content/el')).sort()
  assert(
    actual.every((name) => assets.includes(name)),
    'Unexpected asset in content/el',
  )
  if (mode === '--check') assert.deepEqual(actual, assets)
  const listed = read('pubspec.yaml')
    .split('  assets:\n')[1]
    .trim()
    .split('\n')
    .map((s) => s.trim().replace(/^- content\/el\//, ''))
    .sort()
  assert.deepEqual(listed, assets, 'Unexpected Flutter asset')
  const sources = Object.fromEntries(
    inputs.map((path) => [path, hash(read(path))]),
  )
  const report = {
    version: 2,
    locale: 'el',
    status: 'draft',
    sources,
    categoryTriplesByProfile: summary.length,
    files: {},
  }
  function emit(path, body) {
    if (mode === '--write') writeFileSync(file(path), body)
    else assert(read(path) === body, 'Out of date or altered: ' + path)
  }
  let total = 0
  for (const [key, pack] of Object.entries(packs)) {
    const content =
      JSON.stringify({ ...pack, cards: undefined }).slice(0, -1) +
      ',"cards":[\n' +
      pack.cards.map((row) => JSON.stringify(row)).join(',\n') +
      '\n]}\n'
    const path = 'content/el/' + key + '.json'
    report.files[path] = {
      rows: pack.cards.length,
      keys: new Set(pack.cards.map((r) => r.repeatKey)).size,
      sha256: hash(content),
    }
    total += pack.cards.length
    emit(path, content)
  }
  emit('editorial/manifest.json', JSON.stringify(report, null, 2) + '\n')
  emit(
    'editorial/coverage.csv',
    [
      'profile,category1,category2,category3,' +
        Object.keys(summary[0].counts).join(','),
      ...summary.map((r) =>
        [r.profile, ...r.selected, ...Object.values(r.counts)].join(','),
      ),
    ].join('\n') + '\n',
  )
  console.log(
    mode,
    total,
    'rows,',
    summary.length,
    'profile/category combinations, draft only.',
  )
}
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url)
  run()
