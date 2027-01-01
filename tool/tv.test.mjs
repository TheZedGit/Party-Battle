import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const page = readFileSync('lib/lan/tv_page.dart', 'utf8');
const picker = readFileSync('lib/team_symbol.dart', 'utf8');
const symbols = [...picker.matchAll(/^ {2}'(.)': '/gm)].map(match => match[1]);

// Runs the page's own render function against a minimal document.
function board(teams, active = 0) {
  const nodes = {};
  for (const [, symbol, id] of page.matchAll(/id="(symbol-\d)"[^>]*>(.)</g)) nodes[symbol] = { textContent: id };
  const element = id => nodes[id] ??= { setAttribute() {}, removeAttribute() {} };
  const document = { getElementById: element, documentElement: { style: { setProperty() {} } } };
  const script = page.match(/\(function \(\) \{[\s\S]*?\n {2}var polling = false;/)[0];
  const body = page.slice(page.indexOf('function get(id)'), page.indexOf('function offline()'));
  const context = { document };
  vm.runInNewContext(`${script}\n${body}\nglobalThis.render = render;\n})();`, context);
  const draw = names => {
    context.render({ game: 'Wordplay', phase: '', round: '2 / 4', teams: names, scores: [0, 0], active, seconds: null });
    return [0, 1].map(i => `${element(`symbol-${i}`).textContent}|${element(`name-${i}`).textContent}`);
  };
  return { draw, element, first: draw(teams) };
}

test('the TV shows one mark per team, the one it picked', () => {
  assert.equal(symbols.length, 6);
  for (const symbol of symbols) {
    assert.deepEqual(board([`${symbol} Γάτες`, '◆ Κεραυνοί']).first, [`${symbol}|Γάτες`, '◆|Κεραυνοί']);
  }
});

test('names without a symbol keep the fixed marks', () => {
  const { first, draw } = board(['Αστέρια', '★Κεραυνοί']);
  assert.deepEqual(first, ['▲|Αστέρια', '●|★Κεραυνοί']);
  assert.deepEqual(draw(['■ Α', '✚ Β']), ['■|Α', '✚|Β']);
  assert.deepEqual(draw(['Α', 'Β']), ['▲|Α', '●|Β'], 'an older match after a newer one');
});

test('the TV shows which attempt is played', () => {
  assert.match(page, /id="round"/);
  assert.equal(board(['★ Α', '◆ Β']).element('round').textContent, '2 / 4');
});
