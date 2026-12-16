import '../models/phrase.dart';

/// Global (level- and type-independent) phrase search.
///
/// Pure Dart on purpose: the ranking rules are unit-tested without
/// Flutter, Supabase or the meanings asset. The provider builds a
/// [PhraseSearchIndex] once whenever the phrase list (re)loads and
/// reuses it for every keystroke; Persian meanings are normalized
/// lazily, only when a query actually contains Persian/Arabic script.

/// True when [text] contains Persian/Arabic script, so the caller
/// knows to also search the Persian meanings (and to load them).
bool containsPersianOrArabic(String text) {
  for (final rune in text.runes) {
    if ((rune >= 0x0600 && rune <= 0x06FF) || // Arabic
        (rune >= 0x0750 && rune <= 0x077F) || // Arabic Supplement
        (rune >= 0x08A0 && rune <= 0x08FF) || // Arabic Extended-A
        (rune >= 0xFB50 && rune <= 0xFDFF) || // Presentation Forms-A
        (rune >= 0xFE70 && rune <= 0xFEFF)) {
      // Presentation Forms-B
      return true;
    }
  }
  return false;
}

/// Normalizes text for searching: trimmed, lower-cased, whitespace
/// collapsed, and Persian/Arabic spelling variants folded together
/// (Arabic yeh/kaf to Persian yeh/kaf, teh marbuta to heh, tatweel
/// and vowel marks dropped, ZWNJ treated as a space) so a meaning
/// typed with either keyboard still matches.
String normalizeSearchText(String text) {
  final buffer = StringBuffer();
  for (final rune in text.trim().toLowerCase().runes) {
    switch (rune) {
      case 0x064A: // Arabic yeh -> Persian yeh
        buffer.writeCharCode(0x06CC);
      case 0x0643: // Arabic kaf -> Persian kaf
        buffer.writeCharCode(0x06A9);
      case 0x0629: // teh marbuta -> heh
        buffer.writeCharCode(0x0647);
      case 0x0640: // tatweel
      case 0x064B:
      case 0x064C:
      case 0x064D:
      case 0x064E:
      case 0x064F:
      case 0x0650:
      case 0x0651:
      case 0x0652:
      case 0x0670: // vowel marks / superscript alef
        break;
      case 0x200C: // ZWNJ -> space
      case 0x00A0: // non-breaking space
        buffer.write(' ');
      default:
        buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Level order for ranking ties: none, A1, A2, B1, B2, C1, C2.
/// Unknown levels sort after C2.
int levelOrderRank(String normalizedLevel) {
  const order = ['none', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
  final index = order.indexOf(normalizedLevel);
  return index == -1 ? order.length : index;
}

class PhraseSearchEntry {
  final Phrase phrase;

  /// Normalized phrase text (see [normalizeSearchText]).
  final String normalized;

  /// Whitespace tokens of [normalized].
  final List<String> tokens;
  final int levelRank;
  final int priority;

  factory PhraseSearchEntry(Phrase phrase) {
    final normalized = normalizeSearchText(phrase.phrase);
    return PhraseSearchEntry._(
      phrase,
      normalized,
      normalized.split(' ').where((t) => t.isNotEmpty).toList(),
    );
  }

  PhraseSearchEntry._(this.phrase, this.normalized, this.tokens)
    : levelRank = levelOrderRank(phrase.normalizedLevel),
      priority = phrase.priority ?? 1 << 30;
}

/// Precomputed lowercase search index over every phrase, whatever
/// its level or Phrase/Sentence type. Built once per phrase load
/// (16k+ phrases are fine in memory) so each keystroke is a plain
/// scan of normalized strings, never a re-normalization.
class PhraseSearchIndex {
  final List<PhraseSearchEntry> entries;

  PhraseSearchIndex(List<Phrase> phrases)
    : entries = phrases.map(PhraseSearchEntry.new).toList();

  bool get isEmpty => entries.isEmpty;
}

/// Normalizes a raw meanings map (phrase text -> Persian meaning,
/// as in assets/meanings.json) for searching. Keys are kept both
/// exact and trimmed, mirroring MeaningsService.meaningFor.
Map<String, String> normalizeMeanings(Map<String, String> meanings) {
  final normalized = <String, String>{};
  meanings.forEach((phrase, meaning) {
    final value = normalizeSearchText(meaning);
    if (value.isEmpty) return;
    normalized[phrase] = value;
    normalized[phrase.trim()] = value;
  });
  return normalized;
}

bool _isWordChar(int rune) {
  // Letters/digits in Latin and Persian/Arabic scripts count as
  // word characters; spaces and punctuation are boundaries.
  return (rune >= 0x30 && rune <= 0x39) ||
      (rune >= 0x61 && rune <= 0x7A) ||
      (rune >= 0x00C0 && rune <= 0x024F) ||
      (rune >= 0x0600 && rune <= 0x06FF) ||
      rune == 0x5F; // underscore
}

/// True when [needle] occurs in [haystack] at a word boundary
/// (start of text or after a non-word character).
bool _containsAtWordBoundary(String haystack, String needle) {
  var from = 0;
  while (true) {
    final at = haystack.indexOf(needle, from);
    if (at == -1) return false;
    if (at == 0 || !_isWordChar(haystack.codeUnitAt(at - 1))) {
      return true;
    }
    from = at + 1;
  }
}

/// Rank of [query] against one normalized field, or null when the
/// field does not match:
///   0 exact match, 1 starts-with, 2 word-boundary contains,
///   3 any other substring.
/// Multi-word queries match when every token occurs in the field;
/// the exact full phrase still ranks first, then a full-phrase
/// prefix / word-boundary hit, then all-tokens-at-a-boundary.
int? _rankInField(String field, String query, List<String> queryTokens) {
  if (field.isEmpty) return null;
  if (field == query) return 0;
  if (queryTokens.length == 1) {
    if (field.startsWith(query)) return 1;
    if (_containsAtWordBoundary(field, query)) return 2;
    if (field.contains(query)) return 3;
    return null;
  }
  for (final token in queryTokens) {
    if (!field.contains(token)) return null;
  }
  if (field.startsWith(query)) return 1;
  if (_containsAtWordBoundary(field, query)) return 2;
  final allAtBoundary = queryTokens.every(
    (token) => _containsAtWordBoundary(field, token),
  );
  return allAtBoundary ? 2 : 3;
}

/// Searches every phrase in [index] for [rawQuery], regardless of
/// level or Phrase/Sentence type, so words and sentences containing
/// the searched word both appear. Matching is case-insensitive,
/// trimmed and substring-based on the phrase text; when
/// [normalizedMeanings] is given (Persian/Arabic queries, loaded
/// lazily by the caller) the Persian meaning is searched too and a
/// phrase keeps its best rank across both fields.
///
/// Results are ranked exact, starts-with, word-boundary, substring;
/// ties break by level order (none, A1..C2), then priority, then id.
List<Phrase> searchPhrases(
  PhraseSearchIndex index,
  String rawQuery, {
  Map<String, String>? normalizedMeanings,
}) {
  final query = normalizeSearchText(rawQuery);
  if (query.isEmpty) return const [];
  final queryTokens = query.split(' ').where((t) => t.isNotEmpty).toList();

  final hits = <({PhraseSearchEntry entry, int rank})>[];
  for (final entry in index.entries) {
    var rank = _rankInField(entry.normalized, query, queryTokens);
    final meaning =
        normalizedMeanings?[entry.phrase.phrase] ??
        normalizedMeanings?[entry.phrase.phrase.trim()];
    if (meaning != null) {
      final meaningRank = _rankInField(meaning, query, queryTokens);
      if (meaningRank != null && (rank == null || meaningRank < rank)) {
        rank = meaningRank;
      }
    }
    if (rank != null) hits.add((entry: entry, rank: rank));
  }

  hits.sort((a, b) {
    if (a.rank != b.rank) return a.rank.compareTo(b.rank);
    if (a.entry.levelRank != b.entry.levelRank) {
      return a.entry.levelRank.compareTo(b.entry.levelRank);
    }
    if (a.entry.priority != b.entry.priority) {
      return a.entry.priority.compareTo(b.entry.priority);
    }
    return a.entry.phrase.id.compareTo(b.entry.phrase.id);
  });
  return hits.map((h) => h.entry.phrase).toList();
}
