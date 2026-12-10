// Spaced-repetition review logic for the Memorize quiz, ported from
// the web (AliZok/Memorize, branch master: src/utils/review.js — itself
// a port of apps/api/src/learning/review-logic.ts from
// AliZok/memorize-me-new-version).
//
// Statuses: 'new' -> 'learning' -> 'review' -> 'learned'
const int learnedThreshold = 3; // consecutive correct answers to learn a word

// SM-2-style spacing in days, indexed by correct streak (capped at 5).
const List<int> sm2IntervalDays = [1, 3, 7, 16, 35, 70];

String nextStatusAfterAnswer(
    String current, bool isCorrect, int correctStreak) {
  if (current == 'new') {
    return isCorrect ? 'learning' : 'new';
  }
  if (!isCorrect) return 'learning'; // demotion
  if (correctStreak >= learnedThreshold) return 'learned';
  if (correctStreak == 2) return 'review';
  return 'learning';
}

DateTime nextReviewDate(int correctStreak, [DateTime? from]) {
  final index =
      correctStreak.clamp(0, sm2IntervalDays.length - 1);
  final base = from ?? DateTime.now();
  return DateTime(base.year, base.month, base.day)
      .add(Duration(days: sm2IntervalDays[index]));
}

// Daily streak: same day -> keep (min 1), yesterday -> +1, otherwise reset to 1.
int computeStreak(
    int previousStreak, DateTime? lastActiveDate, DateTime today) {
  if (lastActiveDate == null) return 1;
  DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  final diffDays = day(today).difference(day(lastActiveDate)).inDays;
  if (diffDays == 0) return previousStreak < 1 ? 1 : previousStreak;
  if (diffDays == 1) return previousStreak + 1;
  return 1;
}
