import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Persian meanings for phrases, loaded once from the bundled
/// assets/meanings.json (extracted from the MEANINGS map in the web
/// repo's scripts/generate-persian-voices.mjs; the phrases table has
/// no meaning column). Parsed once and cached for the whole app, so
/// large card grids never re-read or re-parse the asset per card.
class MeaningsService {
  MeaningsService._();

  static final MeaningsService instance = MeaningsService._();

  Map<String, String>? _meanings;
  Future<void>? _loading;

  /// Flips to true once the asset is parsed; card backs listen to it
  /// so a card flipped before loading finished fills in its meaning.
  final ValueNotifier<bool> loadedNotifier = ValueNotifier<bool>(false);

  bool get isLoaded => _meanings != null;

  /// The parsed meanings (phrase text -> Persian meaning), or null
  /// until [load] finishes. Global search reuses this same cache
  /// instead of re-reading the asset.
  Map<String, String>? get meanings => _meanings;

  /// Meaning for [phrase], or null when unknown / not loaded yet.
  /// Lookup mirrors the voice script (MEANINGS[p.phrase]): exact,
  /// case-sensitive phrase text, with a trimmed retry so a stray
  /// space in the database does not hide a known meaning.
  String? meaningFor(String phrase) {
    final meanings = _meanings;
    if (meanings == null) return null;
    return meanings[phrase] ?? meanings[phrase.trim()];
  }

  /// Loads and parses the asset once; concurrent and repeat calls
  /// share the same future. Safe to fire-and-forget at startup.
  Future<void> load() {
    if (_meanings != null) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/meanings.json');
      // ~16,000 entries: parse off the UI isolate so scrolling a
      // large grid never hitches on the first flip.
      _meanings = await compute(_parseMeanings, raw);
      loadedNotifier.value = true;
    } catch (_) {
      // Leave _meanings null: card backs show the graceful Persian
      // placeholder, and a later load() call may retry.
      _loading = null;
    }
  }

  static Map<String, String> _parseMeanings(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((key, value) => MapEntry(key, value.toString()));
  }
}
