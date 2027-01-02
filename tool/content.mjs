import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { numeric, validateNumeric } from './numeric.mjs'
import { rankCards, validateRank } from './rank.mjs'

const root = new URL('../', import.meta.url)
const file = (name) => fileURLToPath(new URL(name, root))
const normalizedText = (body) =>
  body
    .replace(/\r\n/g, '\n')
    .replace(/^\uFEFF/, '')
const read = (name) => normalizedText(readFileSync(file(name), 'utf8'))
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
const surveyInput = 'editorial/survey.json'
const surveyRegistry = 'editorial/survey-intake.json'
// Facts from public CC0 databases. Everything else was written for the project.
const rankFacts = 'editorial/rank.json'
const inputs = [
  ...files
    .filter((f) => !['rank', 'head'].includes(f))
    .map((f) => 'editorial/base/' + f + '.json'),
  rankFacts,
  'tool/rank.mjs',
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
      path === rankFacts
        ? 'WD-CC0, USDA-CC0'
        : path.startsWith('editorial/base/')
          ? 'PB-original-01'
          : 'PB-original-02',
    )
    assert.equal(entry.origin, path === rankFacts ? 'public-cc0' : 'project-original')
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
function exactFields(value, fields) {
  assert(value && typeof value === 'object' && !Array.isArray(value))
  assert.deepEqual(Object.keys(value).sort(), fields.split(' ').sort())
}

function surveyText(value) {
  text(value)
  assert(!/[\p{L}\p{N}._%+-]+@[\p{L}\p{N}.-]+\.[\p{L}]{2,}/u.test(value))
  assert(!/\b\d{3}[- .]\d{3}[- .]\d{4}\b|\b\d{10,}\b/.test(value))
}

export function verifySurveyIntake(registry, body) {
  exactFields(registry, 'sha256')
  assert.equal(registry.sha256, hash(body), 'Review changed input: ' + surveyInput)
  assert(body.endsWith('\n'), 'Survey input must end with a newline')
  const pack = JSON.parse(body)
  validateSurvey(pack)
  return pack
}

const surveyAuthors = {
  FiveThirtyEight: {
    license: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
    url: /^https:\/\/github\.com\/fivethirtyeight\/data\/tree\/[a-f0-9]{40}\/[a-zA-Z0-9_-]+$/,
  },
  'Miroslav Sabo': {
    license: 'CC0 1.0',
    licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
    url: /^https:\/\/www\.kaggle\.com\/datasets\/miroslavsabo\/young-people-survey\/versions\/2$/,
  },
}

export function validateSurvey(pack) {
  const game = 'Popular Answer'
  exactFields(pack, 'version locale game status sources cards')
  assert.equal(pack.version, 2)
  assert.equal(pack.locale, 'el')
  assert.equal(pack.game, game)
  assert.equal(pack.status, 'draft')
  assert(Array.isArray(pack.sources) && pack.sources.length)
  assert(Array.isArray(pack.cards))
  const sources = new Map()
  for (const source of pack.sources) {
    exactFields(source, 'title url author license licenseUrl changes')
    surveyText(source.title)
    surveyText(source.changes)
    assert(!sources.has(source.title), source.title)
    assert(Object.hasOwn(surveyAuthors, source.author), source.author)
    const terms = surveyAuthors[source.author]
    assert.equal(source.license, terms.license)
    assert.equal(source.licenseUrl, terms.licenseUrl)
    assert.match(source.url, terms.url)
    sources.set(source.title, source.author)
  }
  const ids = new Set()
  const questions = new Set()
  const evidenceKeys = new Set()
  const boardKeys = new Set()
  const profileCounts = new Map(profiles.map((profile) => [profile, 0]))
  const usedSources = new Set()
  for (const card of pack.cards) {
    // People either gave one answer or rated every option on its own.
    const rated = card.onePerPerson === false
    exactFields(
      card,
      'id game category origin period profile question population date sampleSize onePerPerson verified evidence source author topic repeatKey status version rows' +
        (rated ? ' measure' : ''),
    )
    if (rated) surveyText(card.measure)
    assert.match(card.topic, /^[a-z0-9-]+$/, card.id)
    assert.match(card.id, /^[a-z0-9-]+$/)
    assert(!ids.has(card.id), card.id)
    ids.add(card.id)
    assert.equal(card.repeatKey, card.id)
    assert.equal(card.game, game)
    assert(categories.slice(0, 2).includes(card.category), card.id)
    assert.equal(card.origin, 'International', card.id)
    assert.equal(card.period, '2010s', card.id)
    assert.equal(card.status, 'draft', card.id)
    assert.equal(card.version, 2, card.id)
    assert(sources.has(card.source), card.id)
    assert.equal(card.author, sources.get(card.source), card.id)
    usedSources.add(card.source)
    for (const field of ['question', 'population', 'evidence']) surveyText(card[field])
    const question = norm(card.question)
    assert(!questions.has(question), card.id)
    questions.add(question)
    const evidenceKey = JSON.stringify([card.source, norm(card.evidence)])
    assert(!evidenceKeys.has(evidenceKey), 'Repeated survey evidence: ' + card.id)
    evidenceKeys.add(evidenceKey)
    assert.match(card.date, /^201\d-\d{2}-\d{2}$/)
    const date = new Date(card.date)
    assert(!Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === card.date, card.id)
    assert(rated || card.onePerPerson === true, card.id)
    assert.equal(card.verified, true, card.id)
    const n = card.sampleSize
    assert(Number.isSafeInteger(n) && n >= 100, card.id)
    assert(Array.isArray(card.rows) && card.rows.length >= 5, card.id)
    const names = new Set()
    let total = 0
    let previous = n
    for (const [index, row] of card.rows.entries()) {
      exactFields(row, 'label aliases count')
      assert(Array.isArray(row.aliases), card.id)
      const variants = new Set()
      for (const label of [row.label, ...row.aliases]) {
        surveyText(label)
        const key = norm(label)
        assert(key && !names.has(key), card.id + ' ' + label)
        variants.add(key)
      }
      for (const name of variants) names.add(name)
      assert(Number.isSafeInteger(row.count) && row.count > 0, card.id)
      assert(row.count <= previous && (index === 0 || index > 5 || row.count < previous), card.id)
      total += row.count
      previous = row.count
    }
    if (!rated) assert.equal(total, n, card.id)
    const boardKey = JSON.stringify(
      card.rows.map((row) => JSON.stringify([norm(row.label), row.count])).sort(),
    )
    assert(!boardKeys.has(boardKey), 'Repeated survey board: ' + card.id)
    boardKeys.add(boardKey)
    const topFive = card.rows.slice(0, 5).reduce((sum, row) => sum + row.count, 0)
    const [top, whole, casual, standard] = rated
      ? [topFive, total, 60, 50]
      : [card.rows[0].count, n, 40, 25]
    const profile =
      100 * top >= casual * whole ? 'Casual' : 100 * top >= standard * whole ? 'Standard' : 'Competitive'
    assert.equal(card.profile, profile, card.id)
    profileCounts.set(profile, profileCounts.get(profile) + 1)
  }
  assert.deepEqual(usedSources, new Set(sources.keys()))
  for (const [profile, count] of profileCounts)
    assert(count >= 4, 'Survey needs at least four ' + profile + ' cards')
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
  const extra = { quiz: numeric(categories) }
  for (const [category, level, answers, ...questions] of lines('knowledge')) {
    assert.equal(questions.length, 3)
    // The first answer is shown. Others that count follow a slash.
    const [answer, others] = answers.split('/')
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
          }[answer] ?? others?.split(',') ?? [],
        evidence: 'Συντακτικό κλειδί κοινής έννοιας · ' + answer,
      })
    }
  }
  extra.head = lines('head').flatMap(
    ([category, profile, kind, targets, ...rest]) => {
      assert(!rest.length && profiles.includes(profile))
      return targets.split(',').map((t) => ({
        id: idFor('pb2-h-', t),
        category,
        profile,
        target: t.trim(),
        kind,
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
    const rows = []
    const batches = []
    if (f === 'rank') {
      for (const card of rankCards(JSON.parse(read(rankFacts))))
        batches.push([[card], card.source])
    } else if (f === 'head') {
      batches.push([extra[f], 'PB-original-02'])
    } else {
      const base = JSON.parse(read('editorial/base/' + f + '.json'))
      assert.equal(base.source, 'PB-original-01')
      batches.push([base.cards, 'PB-original-01'], [extra[f], 'PB-original-02'])
    }
    for (const [batch, source] of batches) {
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
  const [expr, answer] = row.evidence.split('=')
  assert.equal(answer, row.answer)
  assert.equal(arithmetic(expr), Number(answer), row.id)
}
const fields = {
  wordplay: 'target profiles sense',
  head: 'target kind aliases familiarity',
  quiz: 'level prompt answer evidence aliases',
  rank: 'level topic criterion top bottom direction asOf items evidence',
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
      if (f !== 'rank')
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
        const term = JSON.stringify([
          r.game,
          norm(r.target ?? r.action ?? r.prompt).replace(/[\p{P}\s]/gu, ''),
        ])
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
        // The team reads the kind aloud, so it may not give the target away.
        text(r.kind)
        assert(!norm(r.kind).split(' ').some((w) => w.length > 3 && norm(r.target).includes(w)), r.id)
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
        // A rebound still needs a new answer after the first three.
        unique(r.examples, f === 'rush' ? 30 : 5)
        if (f === 'rush') {
          const words = r.examples.map(norm)
          for (const word of words)
            assert(/^[α-ω]+(?:-[α-ω]+)*$/.test(word), 'Word Rush example must be one Greek word: ' + r.id + ' ' + word)
          for (const [length, min] of [
            [5, 20],
            [7, 12],
          ]) {
            const keys = words
              .map((w) => w.replaceAll('-', ''))
              .filter((w) => w.length >= length)
            assert(new Set(keys).size >= min, r.id + ' ' + length)
          }
        }
      }
      if (f === 'rank' || f === 'quiz') {
        assert(levels.slice(0, f === 'quiz' ? 3 : 4).includes(r.level))
        text(r.evidence)
        if (f === 'rank') {
          for (const field of ['criterion', 'top', 'bottom', 'topic']) text(r[field])
          assert(['ascending', 'descending'].includes(r.direction))
          unique(r.items.map((i) => i.label))
          r.items.forEach((i) => text(i.shown))
          validateRank(r)
        } else {
          text(r.prompt)
          text(r.answer)
        }
        if (f === 'rank') continue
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
            if (game === 'Rank It')
              for (const level of levels)
                assert(
                  cards.filter((r) => r.level === level).length >= 4,
                  profile + ' ' + game + ' ' + level + ' ' + selected,
                )
            if (game === 'Rapid Quiz') {
              for (const era of ['Before 2000', '2000s', '2010s', '2020s']) {
                const universal = cards.filter(
                  (r) => r.period === era && r.origin === 'Universal',
                )
                for (const [idx, n] of [12, 7, 4].entries())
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
  const surveyOriginal = readFileSync(file(surveyInput))
  const surveyBody = normalizedText(surveyOriginal.toString('utf8'))
  const survey = verifySurveyIntake(JSON.parse(read(surveyRegistry)), surveyBody)
  const assets = [...files, 'survey'].map((f) => f + '.json').sort()
  if (mode === '--write') mkdirSync(file('content/el'), { recursive: true })
  const actual = readdirSync(file('content/el')).sort()
  assert(
    actual.every((name) => assets.includes(name)),
    'Unexpected asset in content/el',
  )
  if (mode === '--check') assert.deepEqual(actual, assets)
  const sounds = ['correct', 'power', 'reward', 'timeout', 'wrong'].map((cue) => cue + '.wav')
  assert.deepEqual(readdirSync(file('assets/sfx')).sort(), sounds, 'Unexpected sound-effect asset')
  const expected = [
    'native/WHISPER-LICENSES.txt',
    ...assets.map((asset) => 'content/el/' + asset),
    ...sounds.map((sound) => 'assets/sfx/' + sound),
  ].sort()
  const listed = read('pubspec.yaml')
    .split('  assets:\n')[1]
    .trim()
    .split('\n')
    .map((s) => s.trim().replace(/^- /, ''))
    .sort()
  assert.deepEqual(listed, expected, 'Unexpected Flutter asset')
  const sources = Object.fromEntries(
    [...inputs, surveyInput, surveyRegistry].map((path) => [path, hash(read(path))]),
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
  for (const [key, pack] of Object.entries({ ...packs, survey })) {
    const content = key === 'survey' ? surveyBody :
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
    if (key === 'survey') {
      if (mode === '--write') writeFileSync(file(path), surveyOriginal)
      else assert(readFileSync(file(path)).equals(surveyOriginal), 'Out of date or altered: ' + path)
    } else {
      emit(path, content)
    }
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
