import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import {
  build, validate, coverage, verifyIntake, verifySurveyIntake, validateSurvey,
} from './content.mjs'
test('only registered, unchanged project sources may enter a build', () => {
  const registry = JSON.parse(
    readFileSync(new URL('../editorial/intake.json', import.meta.url)),
  )
  verifyIntake(registry)
  const source = registry['editorial/head.txt']
  assert.throws(() => verifyIntake({ ...registry, 'external.json': source }))
  assert.throws(() =>
    verifyIntake({
      ...registry,
      'editorial/head.txt': { ...source, origin: 'unknown' },
    }),
  )
  assert.throws(() =>
    verifyIntake({
      ...registry,
      'editorial/head.txt': { ...source, sha256: 'changed' },
    }),
  )
})
import { numeric, validateNumeric } from './numeric.mjs'
import { distance, rankCards, validateRank } from './rank.mjs'
test('numeric generator checks its answers', () => {
  const quiz = numeric(['Everyday Life'])
  for (const row of quiz) validateNumeric(row)
  assert.throws(() => validateNumeric({ ...quiz[0], answer: '99' }))
})
const facts = () => JSON.parse(readFileSync(new URL('../editorial/rank.json', import.meta.url)))
test('Rank It reveals sourced values only after the answer', () => {
  const cards = rankCards(facts())
  for (const card of cards) validateRank(card)
  const values = new Map(facts().topics.flatMap((t) => t.items.map((i) => [t.key + i.label, i.value])))
  for (const card of cards) {
    for (const item of card.items) assert.equal(item.value, values.get(card.topic + item.label))
  }
  for (const label of ['Ψωμάκια · 63 + 8', 'Πράσινη · 2 m', 'Σίδνεϊ 2000']) {
    const card = structuredClone(cards[0])
    card.items[0].label = label
    assert.throws(() => validateRank(card), undefined, label)
  }
})
test('Rank It refuses facts without a recorded source', () => {
  for (const break_ of [
    (f) => (f.topics[0].source = 'Blog'),
    (f) => (f.sources[0].license = 'CC BY-SA 4.0'),
    (f) => (f.topics[0].items[0].ref = 'Q148'),
    (f) => delete f.topics[0].items[0].ref,
  ]) {
    const copy = facts()
    break_(copy)
    assert.throws(() => rankCards(copy))
  }
})
test('Rank It options get closer from Casual to Competitive', () => {
  const gaps = new Map(facts().topics.map((t) => [t.key, t.gap]))
  const families = Map.groupBy(rankCards(facts()), (card) => card.repeatKey)
  for (const [key, cards] of families) {
    const closest = ({ items }) => {
      const sorted = items.map((i) => i.value).sort((a, b) => a - b)
      return Math.min(...sorted.slice(1).map((v, i) => distance(gaps.get(cards[0].topic), sorted[i], v)))
    }
    for (const card of cards) assert(closest(card) >= 1, key)
    assert(closest(cards[2]) <= closest(cards[0]), key)
    assert.equal(new Set(cards.map((c) => JSON.stringify(c.items))).size, 3, key)
  }
})
test('real build is deterministic, all 56 category triples meet every profile', () => {
  const packs = build()
  assert.deepEqual(packs, build())
  assert.equal(coverage(packs).length, 56 * 3)
  assert.ok(Object.values(packs).flatMap((p) => p.cards).length > 1500)
})
test('reject unknown sources, drafts labelled released, bad identities and incomplete clues', () => {
  const packs = build()
  for (const mutate of [
    (p) => (p.head.cards[0].source = 'unverified'),
    (p) => (p.head.cards[0].status = 'released'),
    (p) => delete p.head.cards[0].kind,
    (p) => (p.head.cards[0].kind = 'ένα ' + p.head.cards[0].target),
    (p) => p.head.cards[0].aliases.push('https://invalid.example'),
    (p) => (p.wordplay.cards[0].profiles.Unverified = ['επιπλέον']),
    (p) => (p.head.cards[1].id = p.head.cards[0].id),
    (p) => (p.head.cards[1].target = p.head.cards[0].target.toUpperCase()),
    (p) => p.wordplay.cards[0].profiles.Standard.pop(),
    (p) => p.rush.cards[0].examples.fill('ίδιο'),
    (p) => (p.actions.cards[0].seatedAction = ''),
    (p) => (p.actions.cards.find((c) => c.game === 'Ten Seconds').examples.length = 4),
    (p) => (p.quiz.cards[0].link = 'https://invalid.example'),
    (p) => (p.survey = p.quiz),
  ]) {
    const copy = structuredClone(packs)
    mutate(copy)
    assert.throws(() => validate(copy))
  }
})

function surveyFixture() {
  const game = 'Popular Answer'
  const source = {
    title: 'FiveThirtyEight fixture',
    url: 'https://github.com/fivethirtyeight/data/tree/' + 'a'.repeat(40) + '/fixture',
    author: 'FiveThirtyEight',
    license: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
    changes: 'Aggregated and translated',
  }
  const profiles = [
    ['Casual', [40, 22, 16, 13, 9]],
    ['Standard', [25, 23, 21, 17, 14]],
    ['Competitive', [24, 23, 21, 17, 15]],
  ]
  return {
    version: 2, locale: 'el', game, status: 'draft', sources: [source],
    cards: profiles.flatMap(([profile, counts], i) =>
      Array.from({ length: 4 }, (_, j) => {
        const id = 'survey-' + i + '-' + j
        return {
          id, game, category: 'Everyday Life', origin: 'International',
          period: '2010s', profile, question: 'Ποια επιλογή ' + i + j + ';',
          population: 'Ερωτηθέντες του δείγματος',
          date: '2017-01-30', sampleSize: 100, onePerPerson: true, verified: true,
          evidence: 'Αθροιστικά αποτελέσματα ' + id,
          source: source.title, author: source.author, topic: id, repeatKey: id, status: 'draft', version: 2,
          rows: counts.map((count, k) => ({
            label: ['Άλφα', 'Βήτα', 'Γάμμα', 'Δέλτα', 'Έψιλον'][k] + ' ' + j,
            aliases: [], count,
          })),
        }
      }),
    ),
  }
}

test('survey intake verifies exact normalized text and validates the verified pack', () => {
  const body = JSON.stringify(surveyFixture()) + '\n'
  const registry = { sha256: createHash('sha256').update(body).digest('hex') }
  assert.deepEqual(verifySurveyIntake(registry, body), surveyFixture())
  assert.throws(() => verifySurveyIntake(registry, body.trimEnd()), /Review changed input/)
  assert.throws(() => verifySurveyIntake(registry, body.replace('Άλφα', 'Άλλο')), /Review changed input/)
  assert.throws(() => verifySurveyIntake({ ...registry, extra: true }, body))
})

test('checked-in survey is included in the real asset and manifest check', () => {
  const tool = fileURLToPath(new URL('./content.mjs', import.meta.url))
  execFileSync(process.execPath, [tool, '--check'])
  const editorial = readFileSync(new URL('../editorial/survey.json', import.meta.url))
  const asset = readFileSync(new URL('../content/el/survey.json', import.meta.url))
  assert.deepEqual(asset, editorial)
})

test('survey validation enforces provenance, aggregate-only schema and runtime eligibility', () => {
  validateSurvey(surveyFixture())
  for (const [description, mutate] of [
    ['missing credit', (p) => delete p.sources[0].changes],
    ['invalid author', (p) => (p.sources[0].author = 'Other')],
    ['unpinned source', (p) => (p.sources[0].url = p.sources[0].url.replace(/a{40}/, 'main'))],
    ['other author on the card', (p) => (p.cards[0].author = 'Other')],
    ['missing topic', (p) => delete p.cards[0].topic],
    ['unmatched credit', (p) => (p.cards[0].source = 'Unknown')],
    ['respondent object', (p) => (p.respondents = [])],
    ['respondent ID', (p) => (p.cards[0].rows[0].respondentId = '123')],
    ['email', (p) => (p.cards[0].rows[0].label = 'someone@example.org')],
    ['duplicate normalized answer', (p) => p.cards[0].rows[0].aliases.push('ΒΗΤΑ 0')],
    ['impossible date', (p) => (p.cards[0].date = '2017-02-29')],
    ['under 100', (p) => (p.cards[0].sampleSize = 99)],
    ['mismatched total', (p) => p.cards[0].rows[0].count++],
    ['not verified', (p) => (p.cards[0].verified = false)],
    ['multiple responses allowed', (p) => (p.cards[0].onePerPerson = false)],
    ['wrong profile', (p) => (p.cards[0].profile = 'Standard')],
    ['fewer than four cards', (p) => p.cards.shift()],
    ['top-five tie', (p) => {
      p.cards[0].rows[1].count = 19
      p.cards[0].rows[2].count = 19
    }],
    ['cutoff tie', (p) => {
      p.cards[0].rows[1].count = 20
      p.cards[0].rows[2].count = 14
      p.cards[0].rows[3].count = 10
      p.cards[0].rows[4].count = 8
      p.cards[0].rows.push({ label: 'Ζήτα', aliases: [], count: 8 })
    }],
  ]) {
    const pack = surveyFixture()
    mutate(pack)
    assert.throws(() => validateSurvey(pack), description)
  }
})

// Everyone rates every option, so one person counts on many rows.
function ratedFixture(counts, profile) {
  const pack = surveyFixture()
  const source = {
    title: 'Rated fixture',
    url: 'https://www.kaggle.com/datasets/miroslavsabo/young-people-survey/versions/2',
    author: 'Miroslav Sabo',
    license: 'CC0 1.0',
    licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
    changes: 'Aggregated and translated',
  }
  pack.sources.push(source)
  pack.cards.push({
    ...pack.cards[0], id: 'rated', repeatKey: 'rated', topic: 'rated', profile,
    question: 'Ποια επιλογή αρέσει;', evidence: 'Βαθμοί', source: source.title,
    author: source.author, onePerPerson: false, measure: 'Βαθμός 4 ή 5 στα 5',
    rows: counts.map((count, i) => ({ label: 'Επιλογή ' + 'αβγδεζηθικλ'[i], aliases: [], count })),
  })
  return pack
}

test('survey accepts ratings where one person counts on many rows', () => {
  // The top five hold 60 %, 50 % and less than half of all the votes.
  for (const [counts, profile] of [
    [[90, 80, 70, 60, 50], 'Casual'],
    [[80, 70, 60, 50, 40, 39, 39, 39, 39, 39, 39], 'Standard'],
    [[90, 89, 88, 87, 86, 85, 85, 85, 85, 85], 'Standard'],
    [[60, 50, 40, 30, 20, 19, 19, 19, 19, 19], 'Casual'],
  ]) validateSurvey(ratedFixture(counts, profile))
  const wide = ratedFixture([90, 89, 88, 87, 86, 85, 85, 85, 85, 85], 'Competitive')
  wide.cards.at(-1).rows.push({ label: 'Επιλογή μ', aliases: [], count: 85 })
  validateSurvey(wide)
})

test('survey rejects broken ratings', () => {
  const good = [90, 80, 70, 60, 50]
  for (const [description, mutate] of [
    ['more people than asked', (c) => (c.rows[0].count = 101)],
    ['no measure', (c) => delete c.measure],
    ['empty measure', (c) => (c.measure = ' ')],
    ['measure on single answers', (c, p) => (p.cards[0].measure = 'Βαθμός')],
    ['tie', (c) => (c.rows[1].count = 70)],
    ['wrong profile', (c) => (c.profile = 'Competitive')],
  ]) {
    const pack = ratedFixture(good, 'Casual')
    mutate(pack.cards.at(-1), pack)
    assert.throws(() => validateSurvey(pack), description)
  }
  const pack = ratedFixture(good, 'Casual')
  pack.sources.at(-1).license = 'CC BY 4.0'
  assert.throws(() => validateSurvey(pack), 'license of another source')
})

test('survey rejects normalized evidence reused within a source', () => {
  const pack = surveyFixture()
  pack.cards[1].evidence = '  ΑΘΡΟΙΣΤΙΚΑ   ΑΠΟΤΕΛΕΣΜΑΤΑ SURVEY-0-0  '
  assert.throws(() => validateSurvey(pack), /Repeated survey evidence/)

  const source = { ...pack.sources[0], title: 'Second fixture', url: pack.sources[0].url + '_two' }
  pack.sources.push(source)
  pack.cards[1].source = source.title
  validateSurvey(pack)
})

test('survey rejects a repeated board under another question and ID', () => {
  const pack = surveyFixture()
  pack.cards[1].rows = pack.cards[0].rows.map((row) => ({
    ...row,
    label: '  ' + row.label.toUpperCase().replace(' ', '   ') + '  ',
    aliases: [row.label + ' εναλλακτικό'],
  }))
  assert.throws(() => validateSurvey(pack), /Repeated survey board/)
})

function runtimePacks() {
  return Object.fromEntries(['actions', 'head', 'quiz', 'rank', 'rush', 'wordplay'].map((name) => [
    name,
    JSON.parse(readFileSync(new URL('../content/el/' + name + '.json', import.meta.url))),
  ]))
}

test('Word Rush accepts hyphenated Greek words and rejects non-word examples', () => {
  const packs = runtimePacks()
  const card = packs.rush.cards[0]
  card.examples.push('πινγκ-πονγκ')
  validate(packs)
  for (const invalid of ['δύο λέξεις', 'λέξη2', 'word', 'λέξη!', '-λέξη', 'δύο--λέξεις']) {
    card.examples[card.examples.length - 1] = invalid
    assert.throws(() => validate(packs), /Word Rush example must be one Greek word/, invalid)
  }
})

test('same-game targets, actions and prompts cannot be repeated with punctuation', () => {
  const packs = runtimePacks()
  for (const [cards, field] of [
    [packs.head.cards, 'target'],
    [packs.actions.cards.filter((card) => card.game === 'Charades'), 'action'],
    [packs.rush.cards, 'prompt'],
  ]) {
    const [first, second] = cards
    const original = second[field]
    second[field] = '«' + first[field].replaceAll(' ', ',  ') + '!»'
    assert.throws(() => validate(packs), /duplicate/, field)
    second[field] = original
  }
})
test('a knowledge question never says an answer the judge accepts', () => {
  const words = (s) =>
    ` ${s.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/ς/g, 'σ').replace(/[^\p{L}\p{N}]+/gu, ' ').trim()} `
  const { cards } = JSON.parse(readFileSync(new URL('../content/el/quiz.json', import.meta.url)))
  const knowledge = cards.filter((card) => card.pattern === 'knowledge')
  assert(knowledge.length > 0)
  const said = knowledge.flatMap((card) =>
    [card.answer, ...card.aliases]
      .filter((answer) => words(card.prompt).includes(words(answer)))
      .map((answer) => `${answer}: ${card.prompt}`),
  )
  assert.deepEqual(said, [])
})
