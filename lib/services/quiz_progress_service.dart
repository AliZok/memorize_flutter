// Local review progress for the Memorize quiz, ported from the web
// (AliZok/Memorize, branch master: src/utils/quizProgress.js).
//
// Kept in Hive under one key (`quiz_progress_box` / `progress`).
// Only quiz answers drive review status — card swiping only records
// "seen" and never touches this.
import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../utils/review_logic.dart';

class QuizProgressService {
  static const String _boxName = 'quiz_progress_box';
  static const String _key = 'progress';

  static Future<Box> _box() async {
    if (Hive.isBoxOpen(_boxName)) return Hive.box(_boxName);
    return Hive.openBox(_boxName);
  }

  static Map<String, dynamic> _blank() {
    return {'phrases': <String, dynamic>{}, 'streak': 0, 'lastActiveDate': null};
  }

  static Future<Map<String, dynamic>> loadProgress() async {
    try {
      final box = await _box();
      final raw = box.get(_key) as String?;
      if (raw == null) return _blank();
      final parsed = jsonDecode(raw) as Map<String, dynamic>;
      final out = _blank();
      out.addAll(parsed);
      out['phrases'] = (parsed['phrases'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), v),
          ) ??
          <String, dynamic>{};
      return out;
    } catch (_) {
      return _blank();
    }
  }

  static Future<void> _save(Map<String, dynamic> state) async {
    try {
      final box = await _box();
      await box.put(_key, jsonEncode(state));
    } catch (_) {
      // Storage full / private mode: quiz still works, progress just isn't kept.
    }
  }

  static String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  // Record one quiz answer. Returns the updated per-phrase record.
  static Future<Map<String, dynamic>> recordAnswer(
      int phraseId, bool isCorrect) async {
    final state = await loadProgress();
    final phrases = Map<String, dynamic>.from(state['phrases'] as Map);
    final prev = (phrases[phraseId.toString()] as Map?) ??
        {
          'status': 'new',
          'correctStreak': 0,
          'nextReviewDate': null,
          'lastActiveDate': null,
        };
    final correctStreak =
        isCorrect ? (prev['correctStreak'] as int? ?? 0) + 1 : 0;
    final status = nextStatusAfterAnswer(
      prev['status'] as String? ?? 'new',
      isCorrect,
      correctStreak,
    );
    final today = _today();
    phrases[phraseId.toString()] = {
      'status': status,
      'correctStreak': correctStreak,
      'nextReviewDate':
          nextReviewDate(correctStreak).toIso8601String(),
      'lastActiveDate': today,
    };
    state['phrases'] = phrases;
    final lastActive = state['lastActiveDate'] as String?;
    state['streak'] = computeStreak(
      state['streak'] as int? ?? 0,
      lastActive == null ? null : DateTime.tryParse(lastActive),
      DateTime.now(),
    );
    state['lastActiveDate'] = today;
    await _save(state);
    return phrases[phraseId.toString()] as Map<String, dynamic>;
  }

  // Phrases whose next review date has arrived (or that were never reviewed).
  static Future<int> getDueCount(List<int> phraseIds) async {
    final state = await loadProgress();
    final phrases = state['phrases'] as Map;
    final today = _today();
    var count = 0;
    for (final id in phraseIds) {
      final p = phrases[id.toString()] as Map?;
      if (p == null ||
          p['nextReviewDate'] == null ||
          (p['nextReviewDate'] as String).substring(0, 10).compareTo(today) <=
              0) {
        count++;
      }
    }
    return count;
  }

  static Future<int> getStreak() async {
    final state = await loadProgress();
    return state['streak'] as int? ?? 0;
  }
}
