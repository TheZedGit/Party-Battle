import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { build, validate, coverage, verifyIntake } from './content.mjs'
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
test('numeric generator checks its answers, measures and ranking', () => {
  const { quiz, rank } = numeric(['Everyday Life'])
  for (const row of [...quiz, ...rank]) validateNumeric(row)
  assert.throws(() => validateNumeric({ ...quiz[0], answer: '99' }))
  rank[0].items[0].value++
  assert.throws(() => validateNumeric(rank[0]))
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
    (p) => p.head.cards[0].aliases.push('https://invalid.example'),
    (p) => (p.wordplay.cards[0].profiles.Unverified = ['επιπλέον']),
    (p) => (p.head.cards[1].id = p.head.cards[0].id),
    (p) => (p.head.cards[1].target = p.head.cards[0].target.toUpperCase()),
    (p) => p.wordplay.cards[0].profiles.Standard.pop(),
    (p) => p.rush.cards[0].examples.fill('ίδιο'),
    (p) => (p.actions.cards[0].seatedAction = ''),
    (p) => (p.quiz.cards[0].link = 'https://invalid.example'),
    (p) => (p.survey = p.quiz),
  ]) {
    const copy = structuredClone(packs)
    mutate(copy)
    assert.throws(() => validate(copy))
  }
})
