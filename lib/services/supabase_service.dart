import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/playlist.dart';
import '../models/phrase.dart';
import '../models/category.dart';

class SupabaseService {
  static const String apiUrl = 'https://owcnilmdizgazpjenyer.supabase.co';
  // Anon (publishable) key — the same one the web app uses
  // (AliZok/Memorize src/store/store.js). Auth and the `profiles` RLS
  // policies only work with this key: the old service_role key bypassed
  // RLS entirely, so any client could read/change every role.
  static const String apiKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im93Y25pbG1kaXpnYXpwamVueWVyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3MDQ4OTA4MDYsImV4cCI6MjAyMDQ2NjgwNn0.AX9GbWpiGWcJ9UMPa70Q09xUTZsbimgwZ6ncnsc31PQ';
  static const String publicStorageBase = '$apiUrl/storage/v1/object/public/';

  static final SupabaseClient client = Supabase.instance.client;

  // Playlists are PER-USER (Ali, 25 Dec 2026): playlists.user_id
  // plus own-row RLS (memorize-playlist-per-user.sql). The explicit
  // user_id filter/insert is defence in depth; guests have none.
  static String? get _currentUserId => client.auth.currentUser?.id;

  // Fetch Playlists: the logged-in user's own PLUS the default
  // playlist(s) (Ali, 27 Dec 2026: the Greetings &
  // Introductions A1 category playlist shows by default even
  // without login; the app also synthesizes it from the
  // category, so no SQL is needed). The default query is
  // guarded: without the is_default column it simply returns
  // nothing instead of breaking playlist loading.
  static Future<List<Playlist>> getAllPlaylists() async {
    final userId = _currentUserId;
    var own = <Playlist>[];
    if (userId != null) {
      final response = await client
          .from('playlists')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      own = (response as List).map((json) => Playlist.fromJson(json)).toList();
    }
    var defaults = <Playlist>[];
    try {
      final response = await client
          .from('playlists')
          .select()
          .eq('is_default', true)
          .order('created_at', ascending: true);
      defaults = (response as List)
          .map((json) => Playlist.fromJson(json))
          .toList();
    } catch (_) {
      defaults = [];
    }
    final ownIds = own.map((p) => p.id).toSet();
    return [...defaults.where((p) => !ownIds.contains(p.id)), ...own];
  }

  // Default playlists this user removed from their own account
  // (hide only, never delete for everyone). Guarded the same
  // way: no table yet -> empty set, local copy still applies.
  static Future<Set<int>> getHiddenPlaylistIds() async {
    final userId = _currentUserId;
    if (userId == null) return {};
    try {
      final response = await client
          .from('user_hidden_playlists')
          .select('playlist_id')
          .eq('user_id', userId);
      return (response as List)
          .map(
            (row) => row['playlist_id'] is int
                ? row['playlist_id'] as int
                : int.parse(row['playlist_id'].toString()),
          )
          .toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<void> hidePlaylistForUser(int playlistId) async {
    final userId = _currentUserId;
    if (userId == null) {
      throw StateError('Login required to remove a playlist');
    }
    await client.from('user_hidden_playlists').upsert({
      'user_id': userId,
      'playlist_id': playlistId,
    }, onConflict: 'user_id,playlist_id');
  }

  // Create Playlist
  static Future<Playlist> createPlaylist(
    String title,
    String? imagePath,
  ) async {
    final userId = _currentUserId;
    if (userId == null) {
      throw StateError('Login required to create a playlist');
    }
    final Map<String, dynamic> data = {'title': title, 'user_id': userId};
    if (imagePath != null) {
      data['image'] = imagePath;
    }
    final response = await client
        .from('playlists')
        .insert(data)
        .select()
        .single();
    return Playlist.fromJson(response);
  }

  // Set the cover of one of the user's OWN playlists (used to
  // give a coverless hand-made «My New Words» row the
  // ready-made cover, Ali 30 Dec 2026). Own-row filter, like
  // deletePlaylist, and the updated row is confirmed.
  static Future<void> updatePlaylistImage(
    int playlistId,
    String imagePath,
  ) async {
    final userId = _currentUserId;
    if (userId == null) {
      throw StateError('Login required to update a playlist');
    }
    final updated = await client
        .from('playlists')
        .update({'image': imagePath})
        .eq('id', playlistId)
        .eq('user_id', userId)
        .select('id');
    if ((updated as List).length != 1) {
      throw StateError('Playlist cover update was not confirmed');
    }
  }

  // Delete Playlist
  static Future<void> deletePlaylist(int playlistId) async {
    // First remove phrase playlist links to avoid FK constraint failures
    final userId = _currentUserId;
    if (userId == null) {
      throw StateError('Login required to delete a playlist');
    }
    await client.from('phrase_playlist').delete().eq('playlist_id', playlistId);
    final deleted = await client
        .from('playlists')
        .delete()
        .eq('id', playlistId)
        .eq('user_id', userId)
        .select('id');
    if ((deleted as List).length != 1) {
      throw StateError('Playlist delete was not confirmed');
    }
  }

  // PostgREST returns at most 1000 rows per request by default, and
  // even the Oxford-only phrase set is ~5k rows, so every unbounded
  // fetch pages through .range() with a stable order until a short
  // page comes back. Without this the app silently saw only the
  // first 1000 phrases and most levels looked empty.
  static const int _pageSize = 1000;

  static Future<List<Map<String, dynamic>>> _fetchAllRows(
    String table, {
    String columns = '*',
    required List<String> orderBy,
    dynamic Function(dynamic query)? filter,
  }) async {
    final rows = <Map<String, dynamic>>[];
    var from = 0;
    while (true) {
      // dynamic: .eq()/.order()/.range() each return a narrower
      // builder type in supabase_flutter.
      dynamic query = client.from(table).select(columns);
      if (filter != null) query = filter(query);
      for (final column in orderBy) {
        query = query.order(column, ascending: true);
      }
      final page = await query.range(from, from + _pageSize - 1);
      final list = List<Map<String, dynamic>>.from(page as List);
      rows.addAll(list);
      if (list.length < _pageSize) break;
      from += _pageSize;
    }
    return rows;
  }

  // Fetch Categories
  static Future<List<Category>> getAllCategories() async {
    final rows = await _fetchAllRows('phrase_categories', orderBy: ['id']);
    return rows.map((json) => Category.fromJson(json)).toList();
  }

  // Fetch Main Categories
  static Future<List<MainCategory>> getAllMainCategories() async {
    final rows = await _fetchAllRows('main_categories', orderBy: ['id']);
    return rows.map((json) => MainCategory.fromJson(json)).toList();
  }

  // Fetch Phrases: Oxford 5000 ONLY (Ali, 25 Dec 2026). The
  // is_oxford5000=true filter runs on the server, so the ~13.9k
  // extra phrases stay in the database untouched (nothing is
  // deleted) but never reach categories, playlists/player,
  // search, quiz or any count in the app. Paged, priority order
  // like the web list.
  static Future<List<Phrase>> getAllPhrases() async {
    final rows = await _fetchAllRows(
      'phrases',
      orderBy: ['priority', 'id'],
      filter: (query) => query.eq('is_oxford5000', true),
    );
    return rows.map((json) => Phrase.fromJson(json)).toList();
  }

  // Playlist Phrase Links
  static Future<List<Map<String, dynamic>>> getAllPhrasePlaylistLinks() async {
    final own = await getAllPlaylists();
    final ids = own.map((p) => p.id).toList();
    if (ids.isEmpty) return [];
    return _fetchAllRows(
      'phrase_playlist',
      columns: 'phrase_id, playlist_id',
      orderBy: ['playlist_id', 'phrase_id'],
      filter: (query) => query.inFilter('playlist_id', ids),
    );
  }

  static Future<void> addPhraseToPlaylist(int phraseId, int playlistId) async {
    await client.from('phrase_playlist').insert({
      'phrase_id': phraseId,
      'playlist_id': playlistId,
    });
  }

  static Future<void> removePhraseFromPlaylist(
    int phraseId,
    int playlistId,
  ) async {
    await client
        .from('phrase_playlist')
        .delete()
        .eq('phrase_id', phraseId)
        .eq('playlist_id', playlistId);
  }

  // Bulk link/unlink helpers for splitting an old merged category
  // playlist into one playlist per level (Ali, 24 Dec 2026).
  // Chunked so a whole category never becomes one oversized
  // request, and the returned rows are counted so a partial write
  // is treated as a failure (the original merged row then stays
  // intact and the next refresh retries).
  static Future<void> addPhrasesToPlaylist(
    List<int> phraseIds,
    int playlistId,
  ) async {
    final ids = phraseIds.toSet().toList();
    for (var i = 0; i < ids.length; i += 100) {
      final chunk = ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100);
      final response = await client
          .from('phrase_playlist')
          .insert([
            for (final phraseId in chunk)
              {'phrase_id': phraseId, 'playlist_id': playlistId},
          ])
          .select('phrase_id, playlist_id');
      if ((response as List).length != chunk.length) {
        throw StateError('Bulk playlist link insert was not fully confirmed');
      }
    }
  }

  static Future<void> removePhrasesFromPlaylist(
    List<int> phraseIds,
    int playlistId,
  ) async {
    final ids = phraseIds.toSet().toList();
    for (var i = 0; i < ids.length; i += 100) {
      final chunk = ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100);
      final response = await client
          .from('phrase_playlist')
          .delete()
          .eq('playlist_id', playlistId)
          .inFilter('phrase_id', chunk)
          .select('phrase_id, playlist_id');
      if ((response as List).length != chunk.length) {
        throw StateError('Bulk playlist link delete was not fully confirmed');
      }
    }
  }

  static Future<List<int>> getPhraseIdsInPlaylist(int playlistId) async {
    final rows = await _fetchAllRows(
      'phrase_playlist',
      columns: 'phrase_id',
      orderBy: ['phrase_id'],
      filter: (query) => query.eq('playlist_id', playlistId),
    );
    return rows
        .map(
          (item) => item['phrase_id'] is int
              ? item['phrase_id'] as int
              : int.parse(item['phrase_id'].toString()),
        )
        .toList();
  }

  // Per-user phrase repeat loops (Ali, 16 Dec 2026): every
  // logged-in learner keeps their OWN main/total loop per phrase
  // in user_phrase_repeats (RLS: own rows only). The phrases
  // table defaults (first_repeat/repeat, boss-set on the web)
  // are never written from the app.
  static Future<List<Map<String, dynamic>>> getUserPhraseRepeats(
    String userId,
  ) async {
    return _fetchAllRows(
      'user_phrase_repeats',
      columns: 'phrase_id, main_loop, total_loop',
      orderBy: ['phrase_id'],
      filter: (query) => query.eq('user_id', userId),
    );
  }

  static Future<void> upsertUserPhraseRepeat({
    required String userId,
    required int phraseId,
    required int mainLoop,
    required int totalLoop,
  }) async {
    await client.from('user_phrase_repeats').upsert({
      'user_id': userId,
      'phrase_id': phraseId,
      'main_loop': mainLoop,
      'total_loop': totalLoop,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,phrase_id');
  }

  // File Upload (Images/Audio)
  // Returns the public Key (e.g., "files/filename.ext")
  static Future<String?> uploadFile(File file, String remoteName) async {
    try {
      final String path = remoteName;
      // Upload to the 'files' bucket
      await client.storage
          .from('files')
          .upload(
            path,
            file,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
          );
      return 'files/$path';
    } catch (e) {
      // If file already exists (conflict), return the key anyway
      if (e.toString().contains('409') ||
          e.toString().contains('already exists')) {
        return 'files/$remoteName';
      }
      print('Error uploading file to Supabase: $e');
      rethrow;
    }
  }

  // Helper to get full public URL for a file key
  static String getPublicUrl(String? fileKey) {
    if (fileKey == null || fileKey.isEmpty) return '';
    if (fileKey.startsWith('http://') || fileKey.startsWith('https://')) {
      return fileKey;
    }
    return '$publicStorageBase$fileKey';
  }
}
