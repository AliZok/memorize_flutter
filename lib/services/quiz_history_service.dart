import 'dart:convert';

import 'local_storage_service.dart';

/// One completed quiz, kept for the profile score-over-time
/// chart (Ali, 28 Dec 2026).
class QuizHistoryEntry {
  final DateTime at;
  final int score;
  final int correct;
  final int total;
  final int percent;
  final String method; // 'picture' or 'dictation'
  final String scope;

  const QuizHistoryEntry({
    required this.at,
    required this.score,
    required this.correct,
    required this.total,
    required this.percent,
    required this.method,
    required this.scope,
  });

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'score': score,
    'correct': correct,
    'total': total,
    'percent': percent,
    'method': method,
    'scope': scope,
  };

  static QuizHistoryEntry? fromJson(Map<String, dynamic> json) {
    final at = DateTime.tryParse('${json['at']}');
    if (at == null) return null;
    int asInt(String key) =>
        json[key] is int ? json[key] as int : int.tryParse('${json[key]}') ?? 0;
    return QuizHistoryEntry(
      at: at,
      score: asInt('score'),
      correct: asInt('correct'),
      total: asInt('total'),
      percent: asInt('percent'),
      method: '${json['method'] ?? 'picture'}',
      scope: '${json['scope'] ?? ''}',
    );
  }
}

/// Quiz history on the device (Ali, 28 Dec 2026): every
/// completed quiz is appended to a JSON list in the existing
/// Hive settings box, so it survives restarts with no new
/// table and nothing for Ali to run. Last 200 kept.
class QuizHistoryService {
  static const String _key = 'quiz_history_v1';
  static const int _cap = 200;

  static List<QuizHistoryEntry> load() {
    try {
      final raw = LocalStorageService.getSetting(_key, defaultValue: '');
      if (raw is! String || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final entries = <QuizHistoryEntry>[];
      for (final item in decoded) {
        if (item is Map) {
          final entry = QuizHistoryEntry.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (entry != null) entries.add(entry);
        }
      }
      entries.sort((a, b) => a.at.compareTo(b.at));
      return entries;
    } catch (_) {
      return [];
    }
  }

  static Future<void> record(QuizHistoryEntry entry) async {
    final entries = load()..add(entry);
    final kept = entries.length > _cap
        ? entries.sublist(entries.length - _cap)
        : entries;
    await LocalStorageService.saveSetting(
      _key,
      jsonEncode(kept.map((e) => e.toJson()).toList()),
    );
  }
}
