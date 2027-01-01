const wordRushSeconds = 30;
const popularAnswerSeconds = 20;
const reboundSeconds = 30;

/// Time for a team to talk over 3–4 or 5–6 options.
int rankItSeconds(int attempt) => attempt < 4 ? 90 : 120;

const _openingOffsets = {
  'Wordplay': [0, 1, 1, 0],
  'Head Guess': [0, 1, 1, 0],
  'Charades': [0, 1, 1, 0, 0, 1],
  'Ten Seconds': [0, 1, 1, 0, 1, 0, 0, 1],
  'Rank It': [0, 1, 1, 0, 1, 0, 0, 1],
  'Popular Answer': [0, 1, 1, 0],
  'Word Rush': [0, 1, 0, 1],
  // All three Fastest Finger questions use the same fallback team.
  'Rapid Quiz': [0, 1, 1, 0, 1, 1, 1],
};

int attemptCount(String game) => _openingOffsets[game]!.length;

int attemptLead(String game, int first, int attempt) =>
    (first + _openingOffsets[game]![attempt]) % 2;

bool sharedAttempt(String game, int attempt) =>
    game == 'Word Rush' || (game == 'Rapid Quiz' && attempt >= 4);

bool offersRebound(int owner, int earned, List<int> scores) =>
    earned == 0 && scores[1 - owner] < scores[owner];

int quizValue(String game, int attempt, int streak) => switch (game) {
  'Rank It' => attempt ~/ 2 + 1,
  'Rapid Quiz' => sharedAttempt(game, attempt) ? 2 : streak + 1,
  _ => throw ArgumentError.value(game, 'game', 'Expected a quiz game'),
};

/// A rebound, or a Head Guess card solved after help, is worth half.
int actionValue({bool half = false}) => half ? 1 : 2;
