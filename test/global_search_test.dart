import 'package:flutter_test/flutter_test.dart';
import 'package:memorize_flutter/models/phrase.dart';
import 'package:memorize_flutter/utils/global_search.dart';

Phrase p(
  int id,
  String phrase, {
  String level = 'A1',
  int? priority,
  int mainCategoryId = 1,
}) => Phrase(
  id: id,
  phrase: phrase,
  level: level,
  priority: priority,
  mainCategoryId: mainCategoryId,
);

List<String> texts(List<Phrase> phrases) =>
    phrases.map((e) => e.phrase).toList();

void main() {
  group('ranking', () {
    final index = PhraseSearchIndex([
      p(1, 'glove'),
      p(2, 'I love you', mainCategoryId: 2),
      p(3, 'lovely'),
      p(4, 'Love'),
      p(5, 'unrelated'),
    ]);

    test('exact, starts-with, word-boundary, substring', () {
      expect(texts(searchPhrases(index, 'love')), [
        'Love',
        'lovely',
        'I love you',
        'glove',
      ]);
    });

    test('case-insensitive and trimmed', () {
      expect(texts(searchPhrases(index, '  LOVE ')), [
        'Love',
        'lovely',
        'I love you',
        'glove',
      ]);
    });

    test('sentence containing the word is found', () {
      expect(texts(searchPhrases(index, 'love')), contains('I love you'));
    });

    test('no match returns empty', () {
      expect(searchPhrases(index, 'zebra'), isEmpty);
      expect(searchPhrases(index, '   '), isEmpty);
    });
  });

  group('multi-token', () {
    final index = PhraseSearchIndex([
      p(1, 'you love I'),
      p(2, 'I love you', mainCategoryId: 2),
      p(3, 'I really love you so much', mainCategoryId: 2),
      p(4, 'I love'),
    ]);

    test('all tokens required, exact full phrase first', () {
      expect(texts(searchPhrases(index, 'I love you')), [
        'I love you',
        'you love I',
        'I really love you so much',
      ]);
    });
  });

  group('level order and priority ties', () {
    test('none, A1..C2 within a rank, then priority, then id', () {
      final index = PhraseSearchIndex([
        p(10, 'apple', level: 'C2'),
        p(11, 'apple', level: 'A1'),
        p(12, 'apple', level: 'none'),
        p(13, 'apple', level: ''),
        p(14, 'apple', level: 'B1', priority: 5),
        p(15, 'apple', level: 'B1', priority: 2),
        p(16, 'apple', level: 'B1'),
      ]);
      expect(searchPhrases(index, 'apple').map((e) => e.id), [
        12,
        13,
        11,
        15,
        14,
        16,
        10,
      ]);
    });

    test('rank beats level: C2 exact before A1 substring', () {
      final index = PhraseSearchIndex([
        p(1, 'pineapple', level: 'A1'),
        p(2, 'apple', level: 'C2'),
      ]);
      expect(searchPhrases(index, 'apple').map((e) => e.id), [2, 1]);
    });
  });

  group('Persian meaning search', () {
    final index = PhraseSearchIndex([
      p(1, 'love', level: 'A1'),
      p(2, 'affection', level: 'C1'),
      p(3, 'glove', level: 'A1'),
    ]);
    final meanings = normalizeMeanings({
      'love': 'عشق، دوست داشتن',
      'affection': 'محبت و عشق',
      'glove': 'دستکش',
    });

    test('detects Persian/Arabic script', () {
      expect(containsPersianOrArabic('عشق'), isTrue);
      expect(containsPersianOrArabic('love'), isFalse);
      expect(containsPersianOrArabic('love عشق'), isTrue);
    });

    test('meaning match returns the phrase, ranked by meaning', () {
      expect(texts(searchPhrases(index, 'عشق', normalizedMeanings: meanings)), [
        'love',
        'affection',
      ]);
    });

    test('without meanings a Persian query matches nothing', () {
      expect(searchPhrases(index, 'عشق'), isEmpty);
    });

    test('Arabic-keyboard spelling still matches Persian meaning', () {
      final idx = PhraseSearchIndex([p(1, 'book')]);
      final m = normalizeMeanings({'book': 'کتاب'});
      // Arabic kaf (U+0643) instead of Persian kaf (U+06A9).
      expect(texts(searchPhrases(idx, 'كتاب', normalizedMeanings: m)), [
        'book',
      ]);
    });
  });
}
