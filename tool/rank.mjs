import assert from 'node:assert/strict'

// Turns the sourced facts of editorial/rank.json into Rank It cards.
// The players see labels only. `shown` is the value revealed after the answer.
const profiles = ['Casual', 'Standard', 'Competitive']
const levels = ['Easy', 'Medium', 'Hard', 'Expert']
const sources = {
  Wikidata: { id: 'WD-CC0', ref: /^Q\d+#P\d+@\d+$/ },
  'USDA FoodData Central': { id: 'USDA-CC0', ref: /^\d+#\d+$/ },
}
// The two levels of each topic, so every level of a category gets its share.
const plan = [
  [0, 2],
  [1, 3],
  [0, 3],
  [1, 2],
]
const number = (value, digits = 0) =>
  new Intl.NumberFormat('el-GR', { maximumFractionDigits: digits }).format(value)
const millions = (value) => number(value / 1e6, value < 1e8 ? 1 : 0) + ' εκατ.'
const formats = {
  year: (v) => String(v),
  people: (v) => millions(v) + ' κάτοικοι',
  units: millions,
  metres: (v) => number(v) + ' μ.',
  cm: (v) => number(v / 100, 2) + ' μ.',
  km: (v) => number(v) + ' χλμ.',
  km2: (v) => number(v) + ' τ. χλμ.',
  latitude: (v) => number(v, 1) + '° βόρεια',
  years: (v) => number(v) + ' χρόνια',
  seats: (v) => 'περίπου ' + number(Math.round(v / 1000) * 1000) + ' θέσεις',
  radius: (v) => number(2 * v) + ' χλμ. διάμετρος',
  distance: (v) => number(v) + ' εκατ. χλμ.',
  atomic: (v) => String(v),
  celsius: (v) => number(v) + ' °C',
  density: (v) => number(v, 1) + ' γρ. ανά κυβικό εκ.',
  kcal: (v) => number(v) + ' θερμίδες',
  grams: (v) => number(v, 1) + ' γρ.',
  mg: (v) => number(v, 1) + ' mg',
}

/** Distance between two neighbours, as a multiple of the smallest allowed. */
export function distance(gap, low, high) {
  const least = parseFloat(gap)
  return gap.endsWith('+')
    ? (high - low) / least
    : Math.log(high / low) / Math.log(least)
}

function subsets(list, size) {
  if (size === 0) return [[]]
  return list.flatMap((item, i) =>
    subsets(list.slice(i + 1), size - 1).map((rest) => [item, ...rest]),
  )
}

/** Far apart for Casual, in between for Standard, close for Competitive. */
function choose(topic, size) {
  const sorted = [...topic.items].sort((a, b) => a.value - b.value)
  const allowed = subsets(sorted, size)
    .map((items) => {
      const steps = items.slice(1).map((item, i) => distance(topic.gap, items[i].value, item.value))
      return { items, least: Math.min(...steps), spread: steps.reduce((a, b) => a + b) }
    })
    .filter(({ least }) => least >= 1)
  assert(allowed.length >= 3, topic.key + ' needs more options for ' + size)
  const far = allowed.reduce((a, b) => (b.least > a.least ? b : a))
  const others = allowed.filter((set) => set !== far).sort((a, b) => a.spread - b.spread)
  return [far, others[others.length >> 1], others[0]].map(({ items }) => items)
}

export function rankCards(facts) {
  assert.deepEqual(facts.sources.map((s) => s.title), Object.keys(sources))
  for (const source of facts.sources) assert.equal(source.license, 'CC0 1.0', source.title)
  const seen = {}
  return facts.topics.flatMap((topic) => {
    const source = sources[topic.source]
    assert(source, topic.key + ' has no approved source')
    for (const { ref, label } of topic.items) assert.match(ref, source.ref, topic.key + ' ' + label)
    const turn = (seen[topic.category] = (seen[topic.category] ?? -1) + 1)
    return plan[turn % plan.length].flatMap((l) => {
      const repeatKey = `ri-${topic.key}-${l}`
      return choose(topic, 3 + l).map((items, p) => ({
        id: repeatKey + '-' + p,
        repeatKey,
        topic: topic.key,
        game: 'Rank It',
        category: topic.category,
        origin: topic.origin,
        profile: profiles[p],
        level: levels[l],
        criterion: topic.criterion,
        top: topic.top,
        bottom: topic.bottom,
        direction: topic.direction,
        source: source.id,
        asOf: facts.checked,
        evidence: topic.source,
        items: items.map(({ label, value }) => ({
          label,
          value,
          shown: formats[topic.format](value),
        })),
      }))
    })
  })
}

const day = /^\d{4}-\d{2}-\d{2}$/
export function validateRank(card) {
  assert.match(card.asOf, day, card.id)
  const source = Object.entries(sources).find(([, { id }]) => id === card.source)
  assert.equal(card.evidence, source?.[0], card.id)
  assert.equal(card.items.length, 3 + levels.indexOf(card.level), card.id)
  for (const item of card.items) {
    assert.deepEqual(Object.keys(item).sort(), ['label', 'shown', 'value'], card.id)
    assert(Number.isFinite(item.value) && item.shown, card.id)
    // The label must not give the answer away.
    assert(!item.label.includes(item.shown), card.id + ' ' + item.label)
    assert(!/\d\s*(?:[×+−]|m|km|kg|g|cm|μ\.|χλμ)(?:\s|$)|\b(?:1[5-9]|20)\d\d\b/u.test(item.label), card.id + ' ' + item.label)
  }
  for (const field of ['value', 'shown'])
    assert.equal(new Set(card.items.map((item) => item[field])).size, card.items.length, card.id + ' ' + field)
}
