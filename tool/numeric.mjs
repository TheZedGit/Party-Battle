import assert from 'node:assert/strict'

// Fictional notebooks, not historical claims. Family indices stay fixed across profiles.
const themes = [
  [
    'παζάρι',
    'βιβλία',
    'κλειδιά',
    'κουτιά',
    'ποτήρια',
    'κεριά',
    'καλάθια',
    'τετράδια',
    'σαπούνια',
    'ρολόγια',
    'μανταλάκια',
    'πιάτα',
    'βάζα',
    'μολύβια',
  ],
  [
    'φούρνος',
    'κουλούρια',
    'καρβέλια',
    'μπισκότα',
    'γλυκά',
    'κέικ',
    'ψωμάκια',
    'πιτάκια',
    'τσουρέκια',
    'κριτσίνια',
    'παξιμάδια',
    'κρουασάν',
    'ταψιά',
    'σιροπιαστά',
  ],
  [
    'φυτώριο',
    'δέντρα',
    'κυκλάμινα',
    'γεράνια',
    'πεύκα',
    'φυτά',
    'έλατα',
    'τριαντάφυλλα',
    'κρίνα',
    'χρυσάνθεμα',
    'βότανα',
    'μπαμπού',
    'γαρύφαλλα',
    'κυπαρίσσια',
  ],
  [
    'στάδιο',
    'μετάλλια',
    'εισιτήρια',
    'κύπελλα',
    'εμπόδια',
    'ακόντια',
    'στεφάνια',
    'δίχτυα',
    'σημαιάκια',
    'χρονόμετρα',
    'παπούτσια',
    'μπαλάκια',
    'στρώματα',
    'καπέλα',
  ],
  [
    'συνεργείο',
    'εργαλεία',
    'κατσαβίδια',
    'κλειδιά',
    'ανταλλακτικά',
    'λάστιχα',
    'τρυπάνια',
    'γάντια',
    'καλώδια',
    'φίλτρα',
    'ελατήρια',
    'γρανάζια',
    'έμβολα',
    'ρουλεμάν',
  ],
  [
    'κατάστημα ηλεκτρονικών',
    'ραδιόφωνα',
    'τηλέφωνα',
    'ακουστικά',
    'ποντίκια',
    'πληκτρολόγια',
    'καλώδια',
    'ηχεία',
    'μικρόφωνα',
    'βύσματα',
    'εξαρτήματα',
    'κουμπιά',
    'ρολόγια',
    'χειριστήρια',
  ],
  [
    'λέσχη επιτραπέζιων',
    'πιόνια',
    'ζάρια',
    'ταμπλό',
    'πλακίδια',
    'πούλια',
    'παζλ',
    'χαρτιά',
    'χρονόμετρα',
    'κουτιά',
    'νομίσματα',
    'κρύσταλλα',
    'κλειδιά',
    'αστέρια',
  ],
  [
    'εργαστήριο',
    'δείγματα',
    'δοχεία',
    'πετρώματα',
    'όργανα',
    'ορυκτά',
    'γυαλιά',
    'θερμόμετρα',
    'μικροσκόπια',
    'φίλτρα',
    'σωληνάρια',
    'γάντια',
    'διαλύματα',
    'σκαφίδια',
  ],
]
const places = [
  ['Αθήνα', 'Πάτρα', 'Λάρισα', 'Καβάλα', 'Βόλος', 'Ρόδος', 'Χανιά', 'Τρίκαλα'],
  [
    'Ρώμη',
    'Λισαβόνα',
    'Πράγα',
    'Παρίσι',
    'Μαδρίτη',
    'Βιέννη',
    'Λονδίνο',
    'Βερολίνο',
  ],
]
const eras = ['Before 2000', '2000s', '2010s', '2020s']
const profiles = ['Casual', 'Standard', 'Competitive']
const levels = ['Easy', 'Medium', 'Hard', 'Expert']
function calculate(a, op, b) {
  switch (op) {
    case '+':
      return a + b
    case '-':
      return a - b
    case '×':
      return a * b
    case '÷':
      return a / b
    default:
      throw Error(op)
  }
}
function quizCard(c, e, k, p) {
  const n = 1 + ((c * 7 + e * 5 + k * 3) % 8)
  const a = 6 + n + p * (11 + e),
    b = 2 + ((n + e + p) % 5),
    d = 2 + ((k + c + p) % 4)
  const item = themes[c][1 + ((k + e * 3) % 13)]
  const x = b * d
  // Each line pairs its phrasing with the operation tree used to check the answer.
  switch (k) {
    case 0:
      return [
        `Υπάρχουν ${a} ${item}. Έρχονται άλλα ${b}. Πόσα είναι τώρα;`,
        a,
        '+',
        b,
      ]
    case 1:
      return [`Από ${a} ${item} δίνεις ${d}. Πόσα σου μένουν;`, a, '-', d]
    case 2:
      return [
        `Για μια συλλογή με ${a} ${item} βρίσκεις πρώτα ${b}. Πόσα λείπουν;`,
        a,
        '-',
        b,
      ]
    case 3:
      return [
        `Μετράς δύο σειρές με ${a} ${item} η καθεμία. Πόσα μετράς συνολικά;`,
        a,
        '×',
        2,
      ]
    case 4:
      return [
        `Χωρίζεις ${x + p * b * 3} ${item} σε ${b} ίσες ομάδες. Πόσα έχει η καθεμία;`,
        x + p * b * 3,
        '÷',
        b,
      ]
    case 5:
      return [
        `Βάζεις ${b + p} ${item} σε κάθε ράφι. Πόσα χρειάζεσαι για ${d + p} ράφια;`,
        b + p,
        '×',
        d + p,
      ]
    case 6:
      return [
        `Από ${a} ${item} χαρίζεις ${b} και παίρνεις άλλα ${d + 3}. Πόσα έχεις;`,
        a,
        '-',
        b,
        '+',
        d + 3,
      ]
    case 7:
      return [
        `Σε ${d + p} σειρές με ${b + 3} ${item} ανά σειρά, αφαιρείς συνολικά ${d}. Πόσα μένουν;`,
        d + p,
        '×',
        b + 3,
        '-',
        d,
      ]
    case 8:
      return [
        `Μοιράζεις ${(a + d) * b} ${item} σε ${b} άτομα. Αν καθένα δώσει ${d} από τα δικά του, πόσα του μένουν;`,
        (a + d) * b,
        '÷',
        b,
        '-',
        d,
      ]
    case 9:
      return [
        `Βρίσκεις ${a} ${item} το πρωί και ${d} το βράδυ. Πόσα βρήκες;`,
        a,
        '+',
        d,
      ]
    case 10:
      return [`Με ${a * 2} ${item}, πόσα ζευγάρια φτιάχνεις;`, a * 2, '÷', 2]
    case 11:
      return [
        `Θέλεις ${a} ${item} και έχεις ήδη ${d}. Πόσα ακόμα χρειάζεσαι;`,
        a,
        '-',
        d,
      ]
    case 12:
      return [
        `Κάθε ομάδα παίρνει ${d + 2} ${item}. Πόσα παίρνουν μαζί ${b + p} ομάδες;`,
        d + 2,
        '×',
        b + p,
      ]
  }
}

export function numeric(categories) {
  const quiz = [],
    rank = []
  for (const [c, category] of categories.entries())
    for (const [e, period] of eras.entries()) {
      const setting = themes[c][0]
      const year = 1990 + 10 * e + ((c + e) % 6)
      for (const [p, profile] of profiles.entries()) {
        for (let k = 0; k < 13; k++) {
          const [question, a, op, b, extra, d] = quizCard(c, e, k, p)
          const mid = calculate(a, op, b)
          const answer = String(extra ? calculate(mid, extra, d) : mid)
          const repeatKey = `pb2-q-${c}-${e}-${k}`
          const region = k < 9 ? -1 : k < 11 ? 0 : 1
          const place =
            region < 0 ? '' : ` · ${places[region][(c + k + e) % 8]}`
          const origin = ['Universal', 'Greek', 'International'][region + 1]
          const level =
            levels[
              k < 4 || k === 9 || k === 11
                ? 0
                : k < 7 || k === 10 || k === 12
                  ? 1
                  : 2
            ]
          quiz.push({
            id: repeatKey + '-' + p,
            repeatKey,
            category,
            profile,
            period,
            origin,
            level,
            pattern: 'operation-' + k,
            prompt: `${setting} · ${year + (k % 3) * (e === 3 ? 0 : 1)}${place}\n${question}`,
            answer,
            aliases: [],
            evidence: `${a}${op}${b}${extra ? extra + d : ''}=${answer}`,
          })
        }
        for (const [l, level] of levels.entries()) {
          const repeatKey = `pb2-r-${c}-${e}-${l}`
          const direction = (e + l + c) % 2 ? 'ascending' : 'descending'
          const step = [13, 6, 2][p]
          const base = 20 + 13 * c + 7 * e + 3 * l + p * 5
          const items = Array.from({ length: 3 + l }, (_, i) => {
            const name = themes[c][1 + ((i + e + l * 2) % 13)]
            const value = base + i * step
            const delta = 2 + ((c + e + i + l) % 8)
            const label =
              p === 0 || i % 3 === 0
                ? String(value)
                : i % 3 === 1
                  ? `${value + delta} − ${delta}`
                  : `${value - delta} + ${delta}`
            return { label: `${name} · ${label}`, value }
          })
          // Keep the solution independent of the order in the shipped array.
          items.push(items.shift())
          rank.push({
            id: repeatKey + '-' + p,
            repeatKey,
            game: 'Rank It',
            category,
            profile,
            level,
            period,
            origin: 'Universal',
            direction,
            unit: 'τεμάχια',
            asOf: null,
            items,
            criterion: `Απογραφή · ${setting} · ${year}. Από τα ${direction === 'ascending' ? 'λιγότερα στα περισσότερα' : 'περισσότερα στα λιγότερα'} τεμάχια.`,
            evidence:
              'Υποθετική απογραφή. Υπολόγισε την ποσότητα δίπλα σε κάθε είδος.',
          })
        }
      }
    }
  return { quiz, rank }
}

export function validateNumeric(row) {
  if (row.items) {
    for (const { label, value } of row.items) {
      const m = / · (\d+)(?: ([+−]) (\d+))?$/u.exec(label)
      assert(m, label)
      assert.equal(
        +m[1] + (m[2] === '−' ? -1 : 1) * Number(m[3] ?? 0),
        value,
        label,
      )
    }
  } else {
    const m = /^(\d+)([+×÷-])(\d+)(?:([+-])(\d+))?=(\d+)$/u.exec(row.evidence)
    assert(m, row.evidence)
    const mid = calculate(+m[1], m[2], +m[3])
    assert.equal(m[4] ? calculate(mid, m[4], +m[5]) : mid, +m[6])
    assert.equal(row.answer, m[6])
    assert.deepEqual(
      row.prompt.split('\n')[1].match(/\d+/g),
      [m[1], m[3], m[5]]
        .filter(Boolean)
        .slice(
          0,
          row.prompt.includes('δύο σειρές')
            ? 1
            : row.prompt.includes('ζευγάρια')
              ? 1
              : 3,
        ),
    )
  }
}
