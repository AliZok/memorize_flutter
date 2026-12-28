// Quiz builder for Memorize (Flutter), ported from the web
// (AliZok/Memorize, branch master: src/utils/quiz.js, itself ported from
// the test flow of AliZok/memorize-me-new-version).
//
// The quiz asks: "which image is this word?" — every phrase already has
// what that needs: `phrase` (English text) + `picture` (image).
import 'dart:math';

import '../models/phrase.dart';
import '../services/supabase_service.dart';

const int questionsPerTest = 10;
const int minPool = 4;

List<T> _shuffle<T>(List<T> list) {
  final out = List<T>.from(list);
  final random = Random();
  for (var i = out.length - 1; i > 0; i--) {
    final j = random.nextInt(i + 1);
    final tmp = out[i];
    out[i] = out[j];
    out[j] = tmp;
  }
  return out;
}

class QuizOption {
  final int phraseId;
  final String wordEnglish;
  final String imageUrl;

  const QuizOption({
    required this.phraseId,
    required this.wordEnglish,
    required this.imageUrl,
  });
}

class QuizQuestion {
  final String questionId;
  final int phraseId;
  final String wordEnglish;
  final String? voiceUrl;
  final String? voiceSecondUrl;
  final List<QuizOption> options;
  // Word specs for the flip back after answering (Ali,
  // 28 Dec 2026): same level/category/type the phrase card
  // back shows.
  final String level;
  final int? categoryId;
  final int? mainCategoryId;

  const QuizQuestion({
    required this.questionId,
    required this.phraseId,
    required this.wordEnglish,
    required this.voiceUrl,
    required this.voiceSecondUrl,
    required this.options,
    this.level = 'none',
    this.categoryId,
    this.mainCategoryId,
  });
}

List<Phrase> _pickDistractors(
  Phrase question,
  List<Phrase> candidates,
  Set<String> usedSets, {
  int count = 3,
}) {
  final sameCategory = candidates
      .where((p) => p.id != question.id && p.categoryId == question.categoryId)
      .toList();
  final sameMain = candidates
      .where(
        (p) =>
            p.id != question.id &&
            p.categoryId != question.categoryId &&
            p.mainCategoryId == question.mainCategoryId,
      )
      .toList();
  final rest = candidates
      .where(
        (p) =>
            p.id != question.id &&
            p.categoryId != question.categoryId &&
            p.mainCategoryId != question.mainCategoryId,
      )
      .toList();
  final ordered = _shuffle([
    ..._shuffle(sameCategory),
    ..._shuffle(sameMain),
    ..._shuffle(rest),
  ]);
  // Prefer a distractor set never used before in this quiz.
  for (var start = 0; start < ordered.length; start++) {
    final picked = ordered.skip(start).take(count).toList();
    if (picked.length < count) break;
    final key = ([...picked.map((p) => p.id), question.id]..sort()).join(',');
    if (!usedSets.contains(key)) {
      usedSets.add(key);
      return picked;
    }
  }
  return ordered.take(count).toList();
}

// pool: phrases. Only phrases with a picture can be asked, because the
// answer IS the picture.
List<QuizQuestion> buildQuiz(
  List<Phrase> pool, {
  int count = questionsPerTest,
}) {
  final withPicture = pool
      .where((p) => p.picture != null && p.picture!.isNotEmpty)
      .toList();
  final questions = _shuffle(withPicture).take(count).toList();
  final usedSets = <String>{};
  final out = <QuizQuestion>[];
  for (var index = 0; index < questions.length; index++) {
    final phrase = questions[index];
    final distractors = _pickDistractors(phrase, withPicture, usedSets);
    final options = _shuffle([phrase, ...distractors])
        .map(
          (p) => QuizOption(
            phraseId: p.id,
            wordEnglish: p.phrase,
            imageUrl: SupabaseService.getPublicUrl(p.picture),
          ),
        )
        .toList();
    out.add(
      QuizQuestion(
        questionId: 'q${index + 1}-${phrase.id}',
        phraseId: phrase.id,
        wordEnglish: phrase.phrase,
        voiceUrl: phrase.voice != null
            ? SupabaseService.getPublicUrl(phrase.voice)
            : null,
        // Second voice = the meaning of the word, played after answering.
        voiceSecondUrl: phrase.voiceSecond != null
            ? SupabaseService.getPublicUrl(phrase.voiceSecond)
            : null,
        options: options,
        level: phrase.normalizedLevel,
        categoryId: phrase.categoryId,
        mainCategoryId: phrase.mainCategoryId,
      ),
    );
  }
  return out;
}

int countWithPicture(List<Phrase> pool) {
  return pool.where((p) => p.picture != null && p.picture!.isNotEmpty).length;
}

// Motivational message by score decile, mirroring the web quiz.
const _messages = [
  "It's okay — just starting is a win by itself. Try again.",
  'A good start. Review a few of these words again.',
  "You're getting there. Turn the mistakes into a playlist and come back.",
  'Going well! Still a few steps away from mastery.',
  'You got half of them right. Keep going.',
  'Very good! More than half correct.',
  'Well done! You are getting close to mastery.',
  'Excellent! Only a few words left to master.',
  'Amazing! You know almost all of them.',
  'Flawless! You got them all. You really learned them.',
];

String motivationalMessage(int correctPercent) {
  final decile = (correctPercent / 10).floor().clamp(0, 9);
  return _messages[decile];
}
