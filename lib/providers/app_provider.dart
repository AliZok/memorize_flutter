import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:path_provider/path_provider.dart';

import '../models/playlist.dart';
import '../models/phrase.dart';
import '../models/category.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../services/language_service.dart';
import '../services/local_storage_service.dart';
import '../services/meanings_service.dart';
import '../services/memorize_audio_handler.dart';
import '../utils/global_search.dart';

class _CategoryPlaylistEntry {
  final Playlist playlist;
  final List<int> ids;
  final Map<String, List<int>> groups;
  final List<String> levels;

  const _CategoryPlaylistEntry({
    required this.playlist,
    required this.ids,
    required this.groups,
    required this.levels,
  });
}

class AppProvider extends ChangeNotifier with WidgetsBindingObserver {
  List<Playlist> _playlists = [];
  List<Phrase> _phrases = [];
  List<Category> _categories = [];
  List<MainCategory> _mainCategories = [];
  Playlist? _selectedPlaylist;
  List<Phrase> _playlistPhrases = [];
  Map<int, List<int>> _playlistLinks = {};
  // Cache for playlistLevelLabel: phrase id -> normalized level,
  // keyed by the exact phrase list it was built from.
  Map<int, String>? _levelByPhraseId;
  List<Phrase>? _levelCacheSource;
  Map<int, bool> _phraseCheckStates = {};
  String _searchPhrase = '';
  // Global search (Ali, 16 Dec 2026): searching ignores the selected
  // level, the Phrase/Sentence tab and the selected category, and
  // finds words and sentences at every level. The raw box text is
  // _searchPhrase; _activeSearchQuery is the debounced query whose
  // results are showing, so clearing the box restores the exact
  // previous tray state (level/tab/category are never touched).
  String _activeSearchQuery = '';
  List<Phrase> _searchResults = const [];
  Timer? _searchDebounce;
  PhraseSearchIndex _searchIndex = PhraseSearchIndex(const []);
  Map<String, String>? _normalizedMeanings;
  Category? _selectedPhraseCategory;
  MainCategory? _selectedMainCategory;
  // CEFR level filter (web: LEVEL_OPTIONS + localStorage
  // 'memorize-level-filter'). STRICT filtering, category area only:
  // a phrase shows only at its own level; playlists/player unaffected.
  // C2 is deactivated in the UI (Ali, 21 Dec 2026): it is not a
  // selectable level, so its category list never shows. Since the
  // Oxford-only switch (Ali, 25 Dec 2026) no C2/'none' phrase is
  // loaded at all (Oxford 5000 ends at C1), so search, quiz and
  // playlists cannot surface them either; the rows stay in the
  // database, only deactivated in the app.
  static const List<({String value, String title})> levelOptions = [
    (value: 'none', title: 'None'),
    (value: 'A1', title: 'A1'),
    (value: 'A2', title: 'A2'),
    (value: 'B1', title: 'B1'),
    (value: 'B2', title: 'B2'),
    (value: 'C1', title: 'C1'),
  ];

  /// Level used when a saved/requested level is deactivated (C2).
  static const String deactivatedLevelFallback = 'C1';
  String _selectedLevel = 'A1';
  // Manager-only items (Ali, 23 Dec 2026): mySentences, important
  // and general playlists plus the None level show only to
  // admin/boss. Normal/guest users never see them; their level
  // falls back to A1 and a hidden saved playlist to the first
  // visible one, without overwriting the saved choices.
  static const Set<String> managerOnlyPlaylistTitles = {
    'mysentences',
    'important',
    'general',
  };
  String? _role;
  // First entry (no saved level yet) defaults to A1 for everyone,
  // admin/boss included (Ali, 30 Dec 2026): 'none' here made
  // _applyManagerOnlyVisibility flip a manager who had never
  // chosen a level to None/آزاد once the role loaded. A level the
  // user actually chose is restored from 'memorize-level-filter'
  // in _loadLocalData and kept.
  String _preferredLevel = 'A1';
  int? _preferredPlaylistId;
  int? _forcedPlaylistFallbackId;
  bool get canManage => _role == 'admin' || _role == 'boss';
  bool isManagerOnlyPlaylist(Playlist playlist) =>
      managerOnlyPlaylistTitles.contains(playlist.title.trim().toLowerCase());
  // Default playlist(s) this user removed from their own
  // account (Ali, 27 Dec 2026): the Greetings &
  // Introductions A1 category playlist shows to everyone,
  // guests included; a logged-in user can hide it for
  // themselves only. Persisted per user (server table + local
  // copy keyed by user id).
  Set<int> _hiddenPlaylistIds = {};
  // Words a logged-in user removed from a DEFAULT playlist
  // (Ali, 28 Dec 2026): the synthesized Greetings playlist has
  // no DB row/link to delete, and a shared default row must
  // not lose the word for everyone, so removal hides the word
  // for this account only — same per-user pattern as hiding
  // the default playlist itself. Persisted locally per user
  // as 'playlistId:phraseId' strings.
  Map<int, Set<int>> _hiddenPlaylistPhraseIds = {};

  void _loadHiddenPlaylistPhrases(String? uid) {
    _hiddenPlaylistPhraseIds = {};
    if (uid == null) return;
    final raw =
        LocalStorageService.getSetting('hiddenPlaylistPhrases:$uid') as List?;
    if (raw == null) return;
    for (final entry in raw) {
      final parts = entry.toString().split(':');
      if (parts.length != 2) continue;
      final playlistId = int.tryParse(parts[0]);
      final phraseId = int.tryParse(parts[1]);
      if (playlistId == null || phraseId == null) continue;
      _hiddenPlaylistPhraseIds.putIfAbsent(playlistId, () => {}).add(phraseId);
    }
  }

  bool _isPhraseHiddenFromPlaylist(int playlistId, int phraseId) =>
      _hiddenPlaylistPhraseIds[playlistId]?.contains(phraseId) ?? false;

  List<int> _visiblePlaylistPhraseIds(int playlistId) =>
      (_playlistLinks[playlistId] ?? const <int>[])
          .where((id) => !_isPhraseHiddenFromPlaylist(playlistId, id))
          .toList();

  // The A1 category Greetings & Introductions IS a default
  // playlist (Ali, 27 Dec 2026): exactly the playlist the
  // category checkbox creates — category title, category
  // picture, A1 badge from its phrases — shown to guests too
  // WITHOUT any SQL/DB playlist row: it is synthesized in the
  // app from that category's Oxford A1 phrases, which guests
  // can already read. Negative id = app-only, never a
  // database row.
  static const int greetingsPlaylistId = -7001;
  static const int greetingsCategoryId = 7;
  static const String greetingsPlaylistTitle = 'Greetings & Introductions';

  Playlist get _greetingsPlaylist {
    String? image;
    for (final c in _categories) {
      if (c.id == greetingsCategoryId) {
        image = c.image;
        break;
      }
    }
    return Playlist(
      id: greetingsPlaylistId,
      title: greetingsPlaylistTitle,
      image: image,
      isDefault: true,
    );
  }

  // A real DB playlist carrying the old wrong name (created by
  // the SQL Ali ran on 27 Dec 2026) must never be shown: the
  // category playlist above replaces it. This literal is a
  // match key only, never displayed.
  bool _isOldGreetingPlaylist(Playlist p) {
    final t = p.title.trim().toLowerCase().replaceAll(' ', '');
    return t == 'greeting-a1' || t == 'greetings-a1';
  }

  // A real category-checkbox playlist with the category title
  // (e.g. Ali ticked Greetings & Introductions in A1 himself)
  // is the same playlist; prefer it over the synthesized one
  // so there is never a duplicate card.
  bool get _hasRealGreetingsPlaylist => _playlists.any(
    (p) =>
        !_isOldGreetingPlaylist(p) &&
        p.title.trim().toLowerCase() == greetingsPlaylistTitle.toLowerCase(),
  );

  bool get _greetingsHidden =>
      _hiddenPlaylistIds.contains(greetingsPlaylistId) ||
      _playlists.any(
        (p) => _isOldGreetingPlaylist(p) && _hiddenPlaylistIds.contains(p.id),
      );

  // (Re)build the synthesized playlist's phrase links from the
  // loaded Oxford phrases: category 7, level A1 only.
  void _syncGreetingsPlaylistLinks() {
    _playlistLinks[greetingsPlaylistId] = _phrases
        .where(
          (ph) =>
              ph.categoryId == greetingsCategoryId &&
              ph.normalizedLevel == 'A1' &&
              ph.isOxford5000 &&
              !_isPhraseHiddenFromPlaylist(greetingsPlaylistId, ph.id),
        )
        .map((ph) => ph.id)
        .toList();
  }

  List<Playlist> get visiblePlaylists {
    final real = _playlists
        .where((p) => !_isOldGreetingPlaylist(p))
        .where((p) => canManage || !isManagerOnlyPlaylist(p))
        .where((p) => !(p.isDefault && _hiddenPlaylistIds.contains(p.id)))
        .toList();
    if (_hasRealGreetingsPlaylist || _greetingsHidden) {
      return real;
    }
    return [_greetingsPlaylist, ...real];
  }

  // «My New Words» (Ali, 30 Dec 2026): one extra ready-made
  // personal playlist for every logged-in user, empty at
  // first, for the new words they collect themselves. Unlike
  // the synthesized Greetings default above this is a REAL
  // per-user row (user_id = owner, is_default = false), so it
  // appears in the tray, every add-to-playlist list/dropdown
  // and the quiz picker through [visiblePlaylists], words can
  // be added/removed like any own playlist, and no other user
  // (or guest) ever sees it: getAllPlaylists only returns the
  // signed-in user's own rows plus shared defaults. Playlist
  // titles are not bilingual in the app (Greetings included),
  // so the title is exactly 'My New Words' in both UI
  // languages. Cover: the titled cover of the Language &
  // Expression category (55), falling back to Study & Skills
  // (59), Education & Learning (33), School & Education (23)
  // — an existing category cover, never a new image.
  static const String myNewWordsTitle = 'My New Words';
  static const List<int> _myNewWordsCoverCategoryIds = [55, 59, 33, 23];

  bool _isMyNewWordsPlaylist(Playlist playlist, String uid) =>
      !playlist.isDefault &&
      playlist.userId == uid &&
      playlist.title.trim().toLowerCase() == myNewWordsTitle.toLowerCase();

  String? get _myNewWordsCover {
    for (final categoryId in _myNewWordsCoverCategoryIds) {
      for (final c in _categories) {
        if (c.id == categoryId && c.image != null && c.image!.isNotEmpty) {
          return SupabaseService.getPublicUrl(c.image);
        }
      }
    }
    return null;
  }

  // Deletion is respected, like hiding the Greetings default:
  // deleting My New Words records a per-user tombstone on this
  // device and it is NOT recreated on later refreshes/logins
  // here. (No server marker exists for a deleted own row, so
  // on a different device it would be created once more;
  // deleting it there records the tombstone there too.)
  // Manually creating a playlist with this exact title clears
  // the tombstone and that row becomes the one.
  bool _myNewWordsDeletedByUser(String uid) =>
      LocalStorageService.getSetting('myNewWordsDeleted:$uid') == true;

  Future<void>? _ensureMyNewWordsFuture;
  String? _ensureMyNewWordsUid;

  /// Creates the user's My New Words playlist if missing.
  /// Repeat/concurrent calls for the same user share one
  /// in-flight run, and the server list is re-checked right
  /// before inserting, so refreshes, repeat logins and a
  /// second device racing the first creation do not produce
  /// duplicates. If duplicates somehow already exist (e.g.
  /// created by hand, or a race before this guard), they are
  /// merged into the oldest one — every word is kept — and
  /// the extra rows are deleted, leaving exactly one.
  /// Guests never get one. Never throws: a failure here must
  /// not break playlist loading; the next refresh retries.
  Future<void> _ensureMyNewWordsPlaylist(String uid) {
    final running = _ensureMyNewWordsFuture;
    if (running != null && _ensureMyNewWordsUid == uid) return running;
    final future = _ensureMyNewWordsPlaylistOnce(uid);
    _ensureMyNewWordsFuture = future;
    _ensureMyNewWordsUid = uid;
    return future.whenComplete(() {
      if (identical(_ensureMyNewWordsFuture, future)) {
        _ensureMyNewWordsFuture = null;
        _ensureMyNewWordsUid = null;
      }
    });
  }

  Future<void> _ensureMyNewWordsPlaylistOnce(String uid) async {
    try {
      if (_myNewWordsDeletedByUser(uid)) return;
      var mine = _playlists
          .where((p) => _isMyNewWordsPlaylist(p, uid))
          .toList();
      if (mine.isEmpty) {
        // Fresh server check right before creating: another
        // refresh/device may have created it since the list
        // above was fetched.
        final fresh = await SupabaseService.getAllPlaylists();
        if (AuthService.currentUser?.id != uid) return;
        mine = fresh.where((p) => _isMyNewWordsPlaylist(p, uid)).toList();
        for (final p in mine) {
          if (!_playlists.any((existing) => existing.id == p.id)) {
            _playlists.add(p);
            _playlistLinks.putIfAbsent(p.id, () => []);
          }
        }
      }
      if (mine.isEmpty) {
        if (AuthService.currentUser?.id != uid) return;
        final created = await SupabaseService.createPlaylist(
          myNewWordsTitle,
          _myNewWordsCover,
        );
        if (AuthService.currentUser?.id != uid) return;
        // After any shared defaults, ahead of the user's other
        // playlists, so it is easy to find in every list.
        final insertAt = _playlists.indexWhere((p) => !p.isDefault);
        _playlists.insert(
          insertAt == -1 ? _playlists.length : insertAt,
          created,
        );
        _playlistLinks[created.id] = [];
        return;
      }
      // Exactly one: merge duplicates into the oldest row.
      mine.sort((a, b) {
        final byDate = (a.createdAt ?? '').compareTo(b.createdAt ?? '');
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
      final keeper = mine.first;
      for (final duplicate in mine.skip(1)) {
        final keeperIds = _playlistLinks.putIfAbsent(keeper.id, () => []);
        final missing = (_playlistLinks[duplicate.id] ?? const <int>[])
            .where((id) => !keeperIds.contains(id))
            .toList();
        if (missing.isNotEmpty) {
          await SupabaseService.addPhrasesToPlaylist(missing, keeper.id);
          keeperIds.addAll(missing);
        }
        await SupabaseService.deletePlaylist(duplicate.id);
        _playlists.removeWhere((p) => p.id == duplicate.id);
        _playlistLinks.remove(duplicate.id);
      }
      // A hand-made row with this title and no cover gets the
      // ready-made cover; an existing cover is never replaced.
      if ((keeper.image == null || keeper.image!.isEmpty) &&
          _myNewWordsCover != null) {
        await SupabaseService.updatePlaylistImage(keeper.id, _myNewWordsCover!);
        final index = _playlists.indexWhere((p) => p.id == keeper.id);
        if (index != -1) {
          _playlists[index] = Playlist(
            id: keeper.id,
            title: keeper.title,
            image: _myNewWordsCover,
            createdAt: keeper.createdAt,
            userId: keeper.userId,
            isDefault: keeper.isDefault,
          );
        }
      }
    } catch (e) {
      debugPrint('Error ensuring My New Words playlist: $e');
    }
  }

  List<({String value, String title})> get visibleLevelOptions => canManage
      ? levelOptions
      : levelOptions.where((o) => o.value != 'none').toList();
  bool _isLoading = true;
  bool _isBusy = false;

  // In-place loading spinners (Ali, 18 Dec 2026): every learner
  // action that takes noticeable time shows a spinner ON the
  // exact control that was tapped (e.g. instead of the tick
  // inside the category checkbox) from the tap until it succeeds
  // or fails, and that control ignores repeat taps meanwhile.
  // These pending sets are that state, keyed by the id of the
  // thing being acted on. They are only entered AFTER the guest
  // check, so guests still get the login notice immediately and
  // never see a spinner-then-fail. On error the pending entry is
  // removed in a finally and the previous state (which the
  // actions below only change on success, or revert) shows again.
  final Set<int> _categoryTogglePending = {};
  final Set<int> _phraseTogglePending = {};
  final Set<int> _playlistDeletePending = {};
  // Counted, not a set: selectPlaylist is also called internally
  // (category toggle, playlist creation), so two overlapping
  // selects of the same playlist must not clear each other's
  // spinner early, and re-selecting must never be blocked.
  final Map<int, int> _playlistSelectPending = {};
  // Repeat saves, keyed 'phraseId:main' / 'phraseId:total' so
  // only the row that was edited spins.
  final Set<String> _repeatSavePending = {};
  bool _creatingPlaylist = false;

  bool isCategoryTogglePending(int categoryId) =>
      _categoryTogglePending.contains(categoryId);
  bool isPhraseTogglePending(int phraseId) =>
      _phraseTogglePending.contains(phraseId);
  bool isPlaylistDeletePending(int playlistId) =>
      _playlistDeletePending.contains(playlistId);
  bool isPlaylistSelectPending(int playlistId) =>
      (_playlistSelectPending[playlistId] ?? 0) > 0;
  bool get isAnyPlaylistSelectPending => _playlistSelectPending.isNotEmpty;
  bool isRepeatSavePending(int phraseId, {required bool isLoop}) =>
      _repeatSavePending.contains('$phraseId:${isLoop ? 'total' : 'main'}');
  bool get isCreatingPlaylist => _creatingPlaylist;

  /// Runs [action] with [id] marked pending in [pending] (the UI
  /// spins that control), always clearing the mark afterwards,
  /// success or error alike.
  Future<T> _withPending<T>(
    Set<int> pending,
    int id,
    Future<T> Function() action,
  ) async {
    pending.add(id);
    notifyListeners();
    try {
      return await action();
    } finally {
      pending.remove(id);
      notifyListeners();
    }
  }

  String? _notice;
  // Playlist the current notice is about, so the toast can show
  // its picture small inside it (Ali, 18 Dec 2026, item 5).
  Playlist? _noticePlaylist;
  // True when the current notice is the guest login prompt, so
  // the toast carries a Login button (Ali, 18 Dec 2026).
  bool _noticeNeedsLogin = false;
  // Playlist active before a category playlist was switched on,
  // so unchecking the category returns to it (item 6).
  int? _playlistBeforeCategory;

  List<Playlist> get playlists => visiblePlaylists;
  List<Phrase> get phrases => _phrases;
  List<Category> get categories => _categories;
  List<MainCategory> get mainCategories => _mainCategories;
  Playlist? get selectedPlaylist => _selectedPlaylist;
  List<Phrase> get playlistPhrases => _playlistPhrases;
  Map<int, bool> get phraseCheckStates => _phraseCheckStates;
  String get searchPhrase => _searchPhrase;

  /// True while global search results replace the category area.
  bool get isSearching => _activeSearchQuery.trim().isNotEmpty;

  /// The debounced query behind [searchResults] (for the header).
  String get activeSearchQuery => _activeSearchQuery.trim();

  /// Ranked global results for [activeSearchQuery], all levels and
  /// both types. The tray caps how many cards it renders.
  List<Phrase> get searchResults => _searchResults;
  Category? get selectedPhraseCategory => _selectedPhraseCategory;
  MainCategory? get selectedMainCategory => _selectedMainCategory;
  String get selectedLevel => _selectedLevel;
  String get selectedLevelTitle =>
      _selectedLevel == 'none' ? _s.noneLevel : _selectedLevel;
  int get selectedMainCategoryId => _selectedMainCategory?.id ?? 1;

  /// Phrase(1)/Sentence(2) always present (web displayMainCategories):
  /// known pair as fallback, titles borrowed from DB when present, so
  /// both toggle buttons exist and are clickable in every level.
  List<MainCategory> get displayMainCategories {
    MainCategory pick(int id, String fallback) {
      for (final mc in _mainCategories) {
        if (mc.id == id) return mc;
      }
      return MainCategory(id: id, title: fallback);
    }

    return [pick(1, 'Phrase'), pick(2, 'Sentence')];
  }

  bool _matchesLevel(Phrase p) => p.normalizedLevel == _selectedLevel;
  bool _matchesType(Phrase p) => p.mainCategoryId == selectedMainCategoryId;

  /// Categories that have at least one word of the selected type at
  /// the selected level (web filteredCategories).
  List<Category> get filteredCategories {
    // One pass over the phrases (16k+) instead of scanning all of
    // them once per category (97 categories).
    final visibleCategoryIds = <int>{};
    for (final p in _phrases) {
      if (p.categoryId != null && _matchesLevel(p) && _matchesType(p)) {
        visibleCategoryIds.add(p.categoryId!);
      }
    }
    return _categories.where((c) => visibleCategoryIds.contains(c.id)).toList();
  }

  bool get hasVisibleNoCategoryPhrases => _phrases.any(
    (p) => p.categoryId == null && _matchesLevel(p) && _matchesType(p),
  );

  bool get hasVisibleCategories =>
      filteredCategories.isNotEmpty || hasVisibleNoCategoryPhrases;

  // UI strings follow the saved UI language (Ali, 28 Dec
  // 2026 bilingual audit); provider has no BuildContext.
  S get _s => S(
    LocalStorageService.getSetting('ui_language', defaultValue: 'fa') != 'en',
  );

  String get categoriesEmptyText =>
      selectedMainCategoryId == 2 ? _s.noSentencesAtLevel : _s.noWordsAtLevel;
  bool get isLoading => _isLoading;
  bool get isBusy => _isBusy;
  String? get notice => _notice;
  Playlist? get noticePlaylist => _noticePlaylist;
  bool get noticeNeedsLogin => _noticeNeedsLogin;

  // --- Per-user phrase repeat loops (Ali, 16 Dec 2026) ---
  // The two repeat inputs the boss sees on each web card (first
  // repeat = main-language/English loop, Loop = total loop) are
  // visible to every learner here. A logged-in user edits them
  // FOR THEMSELVES: values live in user_phrase_repeats (own-row
  // RLS), never in the phrases table. Logged out, the inputs
  // show the phrase defaults, disabled. Playback (playlist
  // autoplay + card) uses the effective values below.
  static const int minRepeatLoop = 1;
  static const int maxRepeatLoop = 20;
  final Map<int, ({int mainLoop, int totalLoop})> _userRepeats = {};
  String? _repeatsUserId;
  bool _dataInitialized = false;
  bool _isLoggedIn = false;
  int _repeatsLoadToken = 0;
  StreamSubscription? _authSubscription;
  // Serializes repeat saves per phrase so rapid stepper taps
  // cannot land in the database out of order.
  final Map<int, Future<void>> _repeatSaveChains = {};
  final Map<int, int> _repeatEditSeq = {};

  bool get isLoggedIn => _isLoggedIn;

  static int clampRepeatLoop(int value) =>
      value.clamp(minRepeatLoop, maxRepeatLoop);

  /// English (main-language) loop for [phrase]: the logged-in
  /// user's own saved value, else the phrase default
  /// (first_repeat normalized to 1..20).
  int effectiveMainLoop(Phrase phrase) =>
      clampRepeatLoop(_userRepeats[phrase.id]?.mainLoop ?? phrase.firstRepeat);

  /// Total loop for [phrase]: the user's own saved value, else
  /// the phrase default (repeat normalized to 1..20).
  int effectiveTotalLoop(Phrase phrase) =>
      clampRepeatLoop(_userRepeats[phrase.id]?.totalLoop ?? phrase.repeat);

  void _initUserRepeats() {
    _onAuthUser(AuthService.currentUser?.id);
    _authSubscription = AuthService.authStateChanges.listen((data) {
      _onAuthUser(data.session?.user.id);
    });
  }

  void _onAuthUser(String? userId) {
    if (userId == null) {
      if (_role != null) {
        _role = null;
        _applyManagerOnlyVisibility();
      }
    } else if (userId != _repeatsUserId) {
      _loadRole(userId);
    }
    if (userId == _repeatsUserId) {
      // Same user (e.g. token refresh): keep the loaded map.
      if (_isLoggedIn != (userId != null)) {
        _isLoggedIn = userId != null;
        notifyListeners();
      }
      return;
    }
    _repeatsUserId = userId;
    _isLoggedIn = userId != null;
    _userRepeats.clear();
    // Per-user playlists (Ali, 25 Dec 2026): on logout / account
    // switch the previous user's playlists leave at once, the
    // on-device cache is dropped, and only the new user's own
    // playlists load. Guests have none.
    if (_dataInitialized) {
      stopPlaying();
      _playlists = [];
      _playlistLinks = {};
      _loadHiddenPlaylistPhrases(userId);
      _selectedPlaylist = null;
      _playlistPhrases = [];
      _phraseCheckStates = {};
      LocalStorageService.savePlaylists([]);
      LocalStorageService.savePlaylistLinks({});
      LocalStorageService.saveSetting('playlistsOwnerId', userId);
      refreshData();
    }
    final token = ++_repeatsLoadToken;
    notifyListeners();
    if (userId == null) return; // Guest: no query, defaults only.
    _loadUserRepeats(userId, token);
  }

  Future<void> _loadRole(String userId) async {
    try {
      final profile = await AuthService.getMyProfile();
      if (_repeatsUserId != userId) return;
      _role = profile?['role'] as String?;
    } catch (e) {
      debugPrint('Error loading role: $e');
      if (_repeatsUserId != userId) return;
      _role = null;
    }
    _applyManagerOnlyVisibility();
    notifyListeners();
  }

  void _applyManagerOnlyVisibility() {
    if (!canManage && _selectedLevel == 'none') {
      _selectedLevel = 'A1';
      _validateSelectedCategory();
    } else if (canManage &&
        _preferredLevel == 'none' &&
        _selectedLevel != 'none') {
      _selectedLevel = 'none';
      _validateSelectedCategory();
    }
    final selected = _selectedPlaylist;
    if (!canManage && selected != null && isManagerOnlyPlaylist(selected)) {
      final fallback = visiblePlaylists.isNotEmpty
          ? visiblePlaylists.first
          : null;
      _forcedPlaylistFallbackId = fallback?.id;
      if (fallback != null) {
        selectPlaylist(fallback, notify: false, persistPreference: false);
      } else {
        stopPlaying();
        _selectedPlaylist = null;
        _applyPlaylistPhrasesFromCache();
      }
    } else if (canManage &&
        _forcedPlaylistFallbackId != null &&
        selected?.id == _forcedPlaylistFallbackId) {
      Playlist? saved;
      for (final pl in _playlists) {
        if (pl.id == _preferredPlaylistId && isManagerOnlyPlaylist(pl)) {
          saved = pl;
          break;
        }
      }
      _forcedPlaylistFallbackId = null;
      if (saved != null) {
        selectPlaylist(saved, notify: false, persistPreference: false);
      }
    }
  }

  Future<void> _loadUserRepeats(String userId, int token) async {
    // Edits made while this load is in flight win over it.
    final editSeqAtStart = Map<int, int>.of(_repeatEditSeq);
    try {
      final rows = await SupabaseService.getUserPhraseRepeats(userId);
      if (token != _repeatsLoadToken || _repeatsUserId != userId) return;
      final editedDuringLoad = <int, ({int mainLoop, int totalLoop})>{
        for (final e in _userRepeats.entries)
          if (_repeatEditSeq[e.key] != editSeqAtStart[e.key]) e.key: e.value,
      };
      _userRepeats.clear();
      for (final row in rows) {
        final phraseId = row['phrase_id'] is int
            ? row['phrase_id'] as int
            : int.tryParse(row['phrase_id'].toString());
        if (phraseId == null) continue;
        int loopOf(Object? v) => clampRepeatLoop(
          v is int ? v : int.tryParse(v.toString()) ?? minRepeatLoop,
        );
        _userRepeats[phraseId] = (
          mainLoop: loopOf(row['main_loop']),
          totalLoop: loopOf(row['total_loop']),
        );
      }
      _userRepeats.addAll(editedDuringLoad);
      notifyListeners();
    } catch (e) {
      // Defaults stay in effect; editing still tries to save.
      debugPrint('Error loading user phrase repeats: $e');
    }
  }

  /// Save the logged-in user's own loop values for [phrase]
  /// (either side may be omitted to keep its current effective
  /// value). Optimistic: the card updates at once; a failed
  /// save reverts and shows a notice. Logged out: no-op, the
  /// inputs are disabled and nothing is ever written.
  Future<void> setUserPhraseRepeat(
    Phrase phrase, {
    int? mainLoop,
    int? totalLoop,
  }) async {
    final userId = _repeatsUserId;
    if (!_isLoggedIn || userId == null) {
      showLoginNotice();
      return;
    }
    final next = (
      mainLoop: clampRepeatLoop(mainLoop ?? effectiveMainLoop(phrase)),
      totalLoop: clampRepeatLoop(totalLoop ?? effectiveTotalLoop(phrase)),
    );
    if (_userRepeats[phrase.id] == next) return;
    final previous = _userRepeats[phrase.id];
    _userRepeats[phrase.id] = next;
    // Spinner on the edited row (main/total) until the save
    // lands or fails; the row's steppers/field disable meanwhile.
    final pendingKeys = <String>[
      if (mainLoop != null) '${phrase.id}:main',
      if (totalLoop != null) '${phrase.id}:total',
    ];
    _repeatSavePending.addAll(pendingKeys);
    notifyListeners();
    final seq = (_repeatEditSeq[phrase.id] ?? 0) + 1;
    _repeatEditSeq[phrase.id] = seq;
    final save = (_repeatSaveChains[phrase.id] ?? Future<void>.value()).then(
      (_) => SupabaseService.upsertUserPhraseRepeat(
        userId: userId,
        phraseId: phrase.id,
        mainLoop: next.mainLoop,
        totalLoop: next.totalLoop,
      ),
    );
    _repeatSaveChains[phrase.id] = save.catchError((_) {});
    try {
      await save;
    } catch (e) {
      // (spinner cleared in the finally below)
      debugPrint('Error saving user phrase repeat: $e');
      // Revert only if no newer edit superseded this one and
      // the same user is still logged in.
      if (_repeatEditSeq[phrase.id] == seq && _repeatsUserId == userId) {
        if (previous == null) {
          _userRepeats.remove(phrase.id);
        } else {
          _userRepeats[phrase.id] = previous;
        }
        showNotice(_s.repeatNotSaved);
        notifyListeners();
      }
    } finally {
      _repeatSavePending.removeAll(pendingKeys);
      notifyListeners();
    }
  }

  Phrase? get currentPhrase {
    if (_phraseCounter == null || _playlistPhrases.isEmpty) return null;
    if (_phraseCounter! < 0 || _phraseCounter! >= _playlistPhrases.length)
      return null;
    return _playlistPhrases[_phraseCounter!];
  }

  final AudioPlayer _audioPlayer = AudioPlayer(
    handleInterruptions: false,
    maxSkipsOnError: 12,
    androidAudioOffloadPreferences: const AndroidAudioOffloadPreferences(
      audioOffloadMode: AndroidAudioOffloadMode.disabled,
    ),
  );
  StreamSubscription? _playerStateSubscription;
  StreamSubscription? _currentIndexSubscription;
  StreamSubscription? _playerErrorSubscription;
  StreamSubscription? _interruptionSubscription;
  StreamSubscription? _becomingNoisySubscription;
  Timer? _keepAliveTimer;
  bool _isPlaying = false;
  bool _isAutoplay = false;
  bool _pausedForCall = false;
  int? _phraseCounter;
  bool _isRandom = false;
  bool _isSecondVoicePlaying = false;
  // Manual (card) playback: which phrase/voice the shared player is
  // playing outside autoplay, so cards can show progress + pause state.
  int? _manualPhraseId;
  bool _manualIsSecond = false;
  int? _secondVoicePhraseId;
  bool _secondVoicePaused = false;
  // English (main) manual voice paused mid-playback, so the
  // card's single English button shows play again (not pause).
  bool _englishVoicePaused = false;
  // Card voice loading spinner: which phrase/voice a manual (card)
  // tap is currently loading, so only that card's button spins.
  // Cleared when playback actually starts (ready + playing), on
  // error/completion, when superseded by another tap, or by the
  // timeout below so it can never spin forever.
  int? _manualLoadingPhraseId;
  bool _manualLoadingIsSecond = false;
  int _manualLoadToken = 0;
  Timer? _manualLoadingTimer;
  int _playToken = 0;
  int _mediaSeq = 0;
  bool _isRefillingQueue = false;
  int? _nextPhraseToEnqueue;
  String? _gapShortPath;
  String? _gapLongPath;
  final List<_QueuedClip> _queueClips = [];
  bool _restartingQueue = false;
  bool _userPaused = false;
  final Map<String, String> _voiceFileCache = {};

  bool get isPlaying => _isPlaying;
  bool get isAutoplay => _isAutoplay;
  bool get isUserPaused => _userPaused;
  int? get phraseCounter => _phraseCounter;
  bool get isRandom => _isRandom;
  bool get isSecondVoicePlaying => _isSecondVoicePlaying;

  // --- Manual playback (seek slider + second-voice pause state) ---
  Stream<Duration> get positionStream => _audioPlayer.positionStream;
  Stream<Duration?> get durationStream => _audioPlayer.durationStream;
  Duration get currentPosition => _audioPlayer.position;
  Duration? get currentDuration => _audioPlayer.duration;
  int? get manualPhraseId => _manualPhraseId;
  bool get manualIsSecond => _manualIsSecond;
  bool get isManualPlaying => _isPlaying && _manualPhraseId != null;

  /// True while [phrase]'s voice (English, or Persian when
  /// [isSecond]) is loading after a card tap and has not started
  /// playing yet: that card's button shows a spinner.
  bool isManualVoiceLoadingFor(Phrase phrase, {required bool isSecond}) {
    return _manualLoadingPhraseId == phrase.id &&
        _manualLoadingIsSecond == isSecond;
  }

  void _beginManualLoading(Phrase phrase, {required bool isSecond}) {
    final token = ++_manualLoadToken;
    _manualLoadingPhraseId = phrase.id;
    _manualLoadingIsSecond = isSecond;
    _manualLoadingTimer?.cancel();
    // Never spin forever: a stalled load gives the button back.
    _manualLoadingTimer = Timer(const Duration(seconds: 15), () {
      if (token != _manualLoadToken) return;
      _manualLoadingPhraseId = null;
      notifyListeners();
    });
  }

  void _clearManualLoading({int? token}) {
    if (token != null && token != _manualLoadToken) return;
    _manualLoadingTimer?.cancel();
    _manualLoadingTimer = null;
    _manualLoadingPhraseId = null;
  }

  /// True when this phrase's second voice is playing standalone
  /// (manual playback, not autoplay) and not paused.
  bool isSecondVoicePlayingFor(Phrase phrase) {
    return !_isAutoplay &&
        _isSecondVoicePlaying &&
        !_secondVoicePaused &&
        _secondVoicePhraseId == phrase.id;
  }

  /// True when this phrase's second voice is paused mid-playback.
  bool isSecondVoicePausedFor(Phrase phrase) {
    return !_isAutoplay &&
        _isSecondVoicePlaying &&
        _secondVoicePaused &&
        _secondVoicePhraseId == phrase.id;
  }

  /// True when this phrase's English voice is playing standalone
  /// (manual playback, not autoplay) and not paused: the card's
  /// single English button shows a pause icon then.
  bool isEnglishVoicePlayingFor(Phrase phrase) {
    return !_isAutoplay &&
        _isPlaying &&
        !_englishVoicePaused &&
        _manualPhraseId == phrase.id &&
        !_manualIsSecond;
  }

  /// Toggle the English voice of [phrase] from its one card
  /// button: play it, or pause/resume it while it is playing
  /// standalone (the same button swaps play/spinner/pause; there
  /// is never a separate play and pause button side by side).
  Future<void> toggleEnglishVoice(Phrase phrase) async {
    final manualEnglish =
        !_isAutoplay && _manualPhraseId == phrase.id && !_manualIsSecond;
    if (manualEnglish && _isPlaying && !_englishVoicePaused) {
      _englishVoicePaused = true;
      // Pausing (even mid-load) ends the loading spinner.
      _clearManualLoading();
      notifyListeners();
      await _audioPlayer.pause();
      notifyListeners();
      return;
    }
    if (manualEnglish && _englishVoicePaused) {
      _englishVoicePaused = false;
      _beginManualLoading(phrase, isSecond: false);
      notifyListeners();
      await _audioPlayer.play();
      // Playback resumed (ready + playing already cleared it via
      // the player-state listener); this covers a resume that
      // completed without a fresh state event.
      _clearManualLoading();
      notifyListeners();
      return;
    }
    await playPhraseVoiceManually(phrase);
  }

  /// Toggle the second voice of [phrase]: play it, or pause/resume it
  /// while it is playing standalone (amber pause icon, like the web).
  Future<void> toggleSecondVoice(Phrase phrase) async {
    final manualSecond =
        !_isAutoplay &&
        _isSecondVoicePlaying &&
        _secondVoicePhraseId == phrase.id;
    if (manualSecond && !_secondVoicePaused) {
      _secondVoicePaused = true;
      // Pausing (even mid-load) ends the loading spinner.
      _clearManualLoading();
      notifyListeners();
      await _audioPlayer.pause();
      notifyListeners();
      return;
    }
    if (manualSecond && _secondVoicePaused) {
      _secondVoicePaused = false;
      _beginManualLoading(phrase, isSecond: true);
      notifyListeners();
      await _audioPlayer.play();
      // Playback resumed (ready + playing already cleared it via
      // the player-state listener); this covers a resume that
      // completed without a fresh state event.
      _clearManualLoading();
      notifyListeners();
      return;
    }
    await playPhraseVoiceManually(phrase, isSecond: true);
  }

  /// Seek the shared player to [position] while playing [phrase]'s
  /// voice (starts it first when another voice is loaded).
  Future<void> seekManual(
    Phrase phrase,
    Duration position, {
    bool isSecond = false,
  }) async {
    if (_manualPhraseId != phrase.id ||
        _manualIsSecond != isSecond ||
        !_audioPlayer.playing) {
      await playPhraseVoiceManually(phrase, isSecond: isSecond);
      await Future.delayed(const Duration(milliseconds: 150));
    }
    try {
      await _audioPlayer.seek(position);
    } catch (_) {
      // Seeking before the duration is known: ignore, the slider retries.
    }
  }

  AppProvider() {
    _isRandom =
        LocalStorageService.getSetting('isRandom', defaultValue: false) == true;
    WidgetsBinding.instance.addObserver(this);
    _initAudioPlayer();
    _bindMediaControls();
    _initUserRepeats();
    _loadLocalData();
    _dataInitialized = true;
    refreshData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) return;
    _resumeAutoplayIfNeeded();
  }

  void _resumeAutoplayIfNeeded() {
    if (!_isAutoplay || _pausedForCall || _userPaused) return;
    _activateAudioSession();
    if (!_audioPlayer.playing) {
      _audioPlayer.play();
    }
  }

  void _bindMediaControls() {
    final handler = MemorizeAudioHandler.instance;
    if (handler == null) return;
    handler.attachPlayer(_audioPlayer);
    handler.onPlay = resumeFromMedia;
    handler.onPause = pauseFromMedia;
    handler.onStop = stopPlaying;
    handler.onSkipNext = skipToNextPhrase;
    handler.onSkipPrevious = skipToPreviousPhrase;
  }

  Future<void> _activateAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.setActive(true);
    } catch (e) {
      debugPrint('Audio session activate failed: $e');
    }
  }

  void _initAudioPlayer() {
    _audioPlayer.setSkipSilenceEnabled(false);
    _playerStateSubscription = _audioPlayer.playerStateStream.listen((state) {
      // Card spinner: loading/buffering keeps it spinning; it
      // stops the moment playback actually starts, and on
      // completion/idle (error or end) it resets to play.
      if (_manualLoadingPhraseId != null &&
          ((state.processingState == ProcessingState.ready && state.playing) ||
              state.processingState == ProcessingState.completed ||
              state.processingState == ProcessingState.idle)) {
        _clearManualLoading();
        notifyListeners();
      }
      if (state.processingState == ProcessingState.completed) {
        _handleAudioCompleted();
      }
    });
    _currentIndexSubscription = _audioPlayer.currentIndexStream.listen(
      _onPlayerIndex,
    );
    _playerErrorSubscription = _audioPlayer.errorStream.listen((error) {
      debugPrint('Audio player error: $error');
      if (_manualLoadingPhraseId != null) {
        _clearManualLoading();
        notifyListeners();
      }
      if (_isAutoplay) {
        _audioPlayer.seekToNext();
      }
    });
    _initAudioInterruptionHandler();
    _ensureSilenceFiles();
  }

  Future<void> _initAudioInterruptionHandler() async {
    try {
      final session = await AudioSession.instance;
      _interruptionSubscription = session.interruptionEventStream.listen((
        event,
      ) {
        if (event.begin) {
          if (event.type == AudioInterruptionType.pause) {
            _pausedForCall = true;
            _audioPlayer.pause();
          }
          return;
        }
        if (event.type == AudioInterruptionType.pause) {
          _pausedForCall = false;
        }
        _resumeAutoplayIfNeeded();
      });
      _becomingNoisySubscription = session.becomingNoisyEventStream.listen((_) {
        pauseFromMedia();
      });
    } catch (e) {
      debugPrint('Audio interruption handler failed: $e');
    }
  }

  void _startKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_isAutoplay || _pausedForCall || _userPaused) return;
      final state = _audioPlayer.processingState;
      if (state == ProcessingState.completed || state == ProcessingState.idle) {
        _handleAudioCompleted();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keepAliveTimer?.cancel();
    _manualLoadingTimer?.cancel();
    _searchDebounce?.cancel();
    _authSubscription?.cancel();
    _playerStateSubscription?.cancel();
    _currentIndexSubscription?.cancel();
    _playerErrorSubscription?.cancel();
    _interruptionSubscription?.cancel();
    _becomingNoisySubscription?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  void showNotice(String message, {Playlist? playlist}) {
    _notice = message;
    _noticePlaylist = playlist;
    _noticeNeedsLogin = false;
    notifyListeners();
  }

  /// Guest tried a change that writes user data (Ali, 18 Dec
  /// 2026): inform them and offer a Login button in the toast,
  /// instead of silently failing or silently allowing it.
  /// Dismissing it changes nothing; learning stays open.
  void showLoginNotice() {
    // Formal wording (Ali, 28 Dec 2026).
    _notice = S(
      LocalStorageService.getSetting('ui_language', defaultValue: 'fa') != 'en',
    ).loginRequired;
    _noticePlaylist = null;
    _noticeNeedsLogin = true;
    notifyListeners();
  }

  void clearNotice() {
    _notice = null;
    _noticePlaylist = null;
    _noticeNeedsLogin = false;
  }

  void _loadLocalData() {
    // Cached playlists/links are only shown to the user they
    // belong to (per-user playlists, Ali 25 Dec 2026); a cache
    // from another account (or before this fix) is ignored and
    // the refresh below loads the current user's own.
    final cacheOwner = LocalStorageService.getSetting('playlistsOwnerId');
    final cacheIsOwn =
        cacheOwner != null && cacheOwner == AuthService.currentUser?.id;
    _playlists = cacheIsOwn ? LocalStorageService.getPlaylists() : [];
    // Oxford-only (Ali, 25 Dec 2026): a cache written before the
    // switch holds every extra phrase and has no is_oxford5000
    // field, so those rows parse as false and are dropped here —
    // extras must not show even for the first frame or offline.
    // The refresh below then loads the real Oxford set.
    _phrases = LocalStorageService.getPhrases()
        .where((p) => p.isOxford5000)
        .toList();
    _rebuildSearchIndex();
    _categories = LocalStorageService.getCategories();
    _mainCategories = LocalStorageService.getMainCategories();
    _playlistLinks = cacheIsOwn ? LocalStorageService.getPlaylistLinks() : {};
    _loadHiddenPlaylistPhrases(AuthService.currentUser?.id);
    _syncGreetingsPlaylistLinks();
    final localUid = AuthService.currentUser?.id;
    if (localUid != null) {
      _hiddenPlaylistIds =
          ((LocalStorageService.getSetting('hiddenPlaylists:$localUid')
                  as List?)
              ?.map((e) => e is int ? e : int.parse(e.toString()))
              .toSet() ??
          const <int>{});
    }
    final storedLevel = LocalStorageService.getSetting('memorize-level-filter');
    if (storedLevel == 'C2') {
      // C2 was selected before it was deactivated: fall back to C1
      // and persist it, so the tray never opens on a hidden level.
      _selectedLevel = deactivatedLevelFallback;
      _preferredLevel = deactivatedLevelFallback;
      LocalStorageService.saveSetting(
        'memorize-level-filter',
        deactivatedLevelFallback,
      );
    } else if (storedLevel is String &&
        levelOptions.any((o) => o.value == storedLevel)) {
      _preferredLevel = storedLevel;
      // None stays hidden until admin/boss role resolves.
      _selectedLevel = storedLevel == 'none' ? 'A1' : storedLevel;
    } else {
      // First entry / nothing saved: A1 (Ali, 30 Dec 2026), and
      // the level button shows A1 from the first frame.
      _preferredLevel = 'A1';
      _selectedLevel = 'A1';
    }

    if (_mainCategories.isNotEmpty) {
      _selectedMainCategory = _mainCategories.first;
    }

    final savedPlaylistId = LocalStorageService.getSetting(
      'selectedPlaylistId',
    );
    _preferredPlaylistId = savedPlaylistId is int ? savedPlaylistId : null;
    if (visiblePlaylists.isNotEmpty) {
      Playlist? found;
      if (savedPlaylistId != null) {
        for (final p in visiblePlaylists) {
          if (p.id == savedPlaylistId) {
            found = p;
            break;
          }
        }
      }
      _selectedPlaylist = found ?? visiblePlaylists.first;
      if (found == null &&
          _playlists.any(
            (p) => p.id == savedPlaylistId && isManagerOnlyPlaylist(p),
          )) {
        _forcedPlaylistFallbackId = _selectedPlaylist!.id;
      }
      _applyPlaylistPhrasesFromCache();
    }
  }

  void _applyPlaylistPhrasesFromCache() {
    if (_selectedPlaylist == null) {
      _playlistPhrases = [];
      _phraseCounter = null;
      _phraseCheckStates = {};
      return;
    }
    final ids = _visiblePlaylistPhraseIds(_selectedPlaylist!.id);
    _playlistPhrases = _phrases.where((p) => ids.contains(p.id)).toList();
    _phraseCheckStates = {for (final p in _phrases) p.id: ids.contains(p.id)};
    _phraseCounter = _playlistPhrases.isNotEmpty ? 0 : null;
  }

  Future<void> refreshData() async {
    _isLoading = true;
    notifyListeners();

    try {
      final fetchedPlaylists = await SupabaseService.getAllPlaylists();
      final fetchedPhrases = await SupabaseService.getAllPhrases();
      final fetchedCategories = await SupabaseService.getAllCategories();
      final fetchedMainCategories =
          await SupabaseService.getAllMainCategories();
      final linksRaw = await SupabaseService.getAllPhrasePlaylistLinks();
      final serverHidden = await SupabaseService.getHiddenPlaylistIds();
      final uid = AuthService.currentUser?.id;
      final localHidden = uid == null
          ? const <int>{}
          : ((LocalStorageService.getSetting('hiddenPlaylists:$uid') as List?)
                    ?.map((e) => e is int ? e : int.parse(e.toString()))
                    .toSet() ??
                const <int>{});
      _hiddenPlaylistIds = {...serverHidden, ...localHidden};
      _loadHiddenPlaylistPhrases(uid);

      _playlists = fetchedPlaylists;
      // Server already filters is_oxford5000=true; re-check here
      // so _phrases (categories, search index, quiz pool, player
      // queue and every count derived from it) is Oxford-only by
      // construction, whatever a future query change returns.
      _phrases = fetchedPhrases.where((p) => p.isOxford5000).toList();
      _rebuildSearchIndex();
      _categories = fetchedCategories;
      _mainCategories = fetchedMainCategories;

      _playlistLinks = {};
      for (final row in linksRaw) {
        final playlistId = row['playlist_id'] is int
            ? row['playlist_id'] as int
            : int.parse(row['playlist_id'].toString());
        final phraseId = row['phrase_id'] is int
            ? row['phrase_id'] as int
            : int.parse(row['phrase_id'].toString());
        _playlistLinks.putIfAbsent(playlistId, () => []);
        _playlistLinks[playlistId]!.add(phraseId);
      }

      _syncGreetingsPlaylistLinks();

      // Split old merged category playlists BEFORE caching/selecting
      // (Ali, 24 Dec 2026): Food & Drink must appear as two options,
      // A2 and B1, never one "A2 · B1" option. Writes, so logged-in
      // only; _isLoading covers the repair.
      var splitReplacements = <int, int>{};
      if (_isLoggedIn && _phrases.isNotEmpty && _categories.isNotEmpty) {
        splitReplacements = await _splitMergedCategoryPlaylists();
      }

      // My New Words (Ali, 30 Dec 2026): every logged-in user
      // gets exactly one, created here on the first refresh
      // that finds it missing (categories are loaded, so its
      // cover can come from the Language & Expression
      // category). Guests get none. _isLoading already covers
      // this; it runs before caching/selection below so the
      // new row is cached and listed at once.
      if (uid != null) {
        await _ensureMyNewWordsPlaylist(uid);
      }

      await LocalStorageService.savePlaylists(_playlists);
      await LocalStorageService.saveSetting(
        'playlistsOwnerId',
        AuthService.currentUser?.id,
      );
      await LocalStorageService.savePhrases(_phrases);
      await LocalStorageService.saveCategories(fetchedCategories);
      await LocalStorageService.saveMainCategories(fetchedMainCategories);
      await LocalStorageService.savePlaylistLinks(_playlistLinks);

      if (_mainCategories.isNotEmpty && _selectedMainCategory == null) {
        _selectedMainCategory = _mainCategories.first;
      }

      final rawSavedPlaylistId = LocalStorageService.getSetting(
        'selectedPlaylistId',
      );
      // If the saved row was merged/duplicate and got split, follow
      // it to the separate playlist for the selected level.
      final savedPlaylistId = rawSavedPlaylistId is int
          ? (splitReplacements[rawSavedPlaylistId] ?? rawSavedPlaylistId)
          : null;
      _preferredPlaylistId = savedPlaylistId;
      if (visiblePlaylists.isNotEmpty) {
        Playlist? found;
        if (savedPlaylistId != null) {
          for (final p in visiblePlaylists) {
            if (p.id == savedPlaylistId) {
              found = p;
              break;
            }
          }
        }
        final savedIsHidden =
            found == null &&
            _playlists.any(
              (p) => p.id == savedPlaylistId && isManagerOnlyPlaylist(p),
            );
        _selectedPlaylist = found ?? visiblePlaylists.first;
        if (savedIsHidden) {
          _forcedPlaylistFallbackId = _selectedPlaylist!.id;
        } else {
          LocalStorageService.saveSetting(
            'selectedPlaylistId',
            _selectedPlaylist!.id,
          );
          _preferredPlaylistId = _selectedPlaylist!.id;
        }
      } else {
        _selectedPlaylist = null;
      }

      _applyPlaylistPhrasesFromCache();
    } catch (e) {
      debugPrint('Error fetching data from Supabase: $e');
      _applyPlaylistPhrasesFromCache();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectPlaylist(
    Playlist playlist, {
    bool notify = true,
    bool persistPreference = true,
  }) async {
    // The switch itself applies from cache at once; the spinner
    // (on the tapped playlist card / dropdown button) covers the
    // phrase-id fetch that follows, until it lands or fails.
    _playlistSelectPending[playlist.id] =
        (_playlistSelectPending[playlist.id] ?? 0) + 1;
    final switched = _selectedPlaylist?.id != playlist.id;
    _selectedPlaylist = playlist;
    if (notify && switched) {
      showNotice(_s.activePlaylistNotice(playlist.title), playlist: playlist);
    }
    if (persistPreference) {
      _preferredPlaylistId = playlist.id;
      _forcedPlaylistFallbackId = null;
      LocalStorageService.saveSetting('selectedPlaylistId', playlist.id);
    }
    stopPlaying();
    _applyPlaylistPhrasesFromCache();
    notifyListeners();

    try {
      if (playlist.id == greetingsPlaylistId) {
        // Synthesized from the category; no DB row to fetch.
        _syncGreetingsPlaylistLinks();
        _applyPlaylistPhrasesFromCache();
        notifyListeners();
        return;
      }
      final ids = await SupabaseService.getPhraseIdsInPlaylist(playlist.id);
      _playlistLinks[playlist.id] = ids;
      await LocalStorageService.savePlaylistLinks(_playlistLinks);
      _applyPlaylistPhrasesFromCache();
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading playlist phrases: $e');
    } finally {
      final left = (_playlistSelectPending[playlist.id] ?? 1) - 1;
      if (left <= 0) {
        _playlistSelectPending.remove(playlist.id);
      } else {
        _playlistSelectPending[playlist.id] = left;
      }
      notifyListeners();
    }
  }

  /// Updates the search box text. Results follow after a ~200ms
  /// debounce; clearing applies immediately and returns to the
  /// previous tray state. Never changes the selected level, the
  /// Phrase/Sentence tab or the selected category.
  void setSearchPhrase(String query) {
    _searchPhrase = query;
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      _activeSearchQuery = '';
      _searchResults = const [];
      notifyListeners();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 200), () {
      _activeSearchQuery = _searchPhrase;
      _runSearch();
      notifyListeners();
    });
    notifyListeners();
  }

  void _rebuildSearchIndex() {
    _searchIndex = PhraseSearchIndex(_phrases);
    if (isSearching) _runSearch();
  }

  void _runSearch() {
    final query = _activeSearchQuery;
    if (query.trim().isEmpty) {
      _searchResults = const [];
      return;
    }
    Map<String, String>? meanings;
    if (containsPersianOrArabic(query)) {
      // Persian meaning search: reuse the card-flip meanings cache,
      // loading it lazily on this first Persian query. English
      // search never waits on the asset.
      final service = MeaningsService.instance;
      if (service.isLoaded) {
        meanings = _normalizedMeanings ??= normalizeMeanings(service.meanings!);
      } else {
        service.load().then((_) {
          // Re-run only if this query is still the active one.
          if (_activeSearchQuery == query && service.isLoaded) {
            _runSearch();
            notifyListeners();
          }
        });
      }
    }
    _searchResults = searchPhrases(
      _searchIndex,
      query,
      normalizedMeanings: meanings,
    );
  }

  void selectPhraseCategory(Category? category) {
    _selectedPhraseCategory = category;
    notifyListeners();
  }

  void selectNoCategory() {
    _selectedPhraseCategory = Category(id: -1, title: _s.noCategory);
    notifyListeners();
  }

  void clearPhraseCategory() {
    _selectedPhraseCategory = null;
    notifyListeners();
  }

  void selectMainCategory(MainCategory category) {
    _selectedMainCategory = category;
    _validateSelectedCategory();
    notifyListeners();
  }

  void setSelectedLevel(String level) {
    // C2 is deactivated and not selectable; treat any request for
    // it as the fallback level instead of opening its list.
    if (level == 'C2') level = deactivatedLevelFallback;
    if (level == 'none' && !canManage) level = 'A1';
    if (!levelOptions.any((o) => o.value == level)) return;
    _selectedLevel = level;
    _preferredLevel = level;
    LocalStorageService.saveSetting('memorize-level-filter', level);
    _validateSelectedCategory();
    notifyListeners();
  }

  // If the selected category has no word under the new level+type,
  // clear back to the category cards (web behaviour). Playlists and
  // the player queue are never touched by level/type changes.
  void _validateSelectedCategory() {
    final sel = _selectedPhraseCategory;
    if (sel == null) return;
    final has = _phrases.any(
      (p) =>
          _matchesLevel(p) &&
          _matchesType(p) &&
          (sel.id == -1 ? p.categoryId == null : p.categoryId == sel.id),
    );
    if (!has) _selectedPhraseCategory = null;
  }

  /// Words of the selected category in the categories tray when NOT
  /// searching. STRICT level filtering (category area only, like
  /// the web): a selected category shows only its words at the
  /// selected level + type. No category selected -> no word cards
  /// (category cards only). Searching is global instead and lives
  /// in [searchResults]; it never goes through this filter.
  List<Phrase> get libraryPhrases {
    return _phrases.where((p) {
      if (!_matchesLevel(p)) return false;
      if (_selectedPhraseCategory == null) return false;
      if (!_matchesType(p)) return false;
      if (_selectedPhraseCategory!.id == -1) {
        return p.categoryId == null;
      }
      return p.categoryId == _selectedPhraseCategory!.id;
    }).toList();
  }

  // Oxford phrase ids, cached against the exact phrase list they
  // were built from (same pattern as the level-label cache).
  Set<int>? _oxfordIdsCache;
  List<Phrase>? _oxfordIdsSource;
  Set<int> get _oxfordIds {
    if (_oxfordIdsCache == null || !identical(_oxfordIdsSource, _phrases)) {
      _oxfordIdsSource = _phrases;
      _oxfordIdsCache = {for (final ph in _phrases) ph.id};
    }
    return _oxfordIdsCache!;
  }

  /// True when [playlist] holds no Oxford word. Raw links to
  /// deactivated extra phrases stay in the database (and in
  /// _playlistLinks, so the merged-playlist repair still sees
  /// them and never prunes/deletes them), but they are invisible:
  /// a playlist of only extras reads as empty, exactly like the
  /// player queue, which intersects links with _phrases.
  bool isPlaylistEmpty(Playlist playlist) {
    return playlistWordCount(playlist) == 0;
  }

  /// Exact number of Oxford words currently in [playlist], for
  /// the delete confirmation (Ali, 21 Dec 2026) and playlist
  /// counts. Links for every playlist are loaded in refreshData,
  /// so this is the real visible count even for a playlist that
  /// is not selected; links to deactivated extras do not count.
  int playlistWordCount(Playlist playlist) {
    final oxfordIds = _oxfordIds;
    return _visiblePlaylistPhraseIds(playlist.id)
        .where(oxfordIds.contains)
        .length;
  }

  Future<Map<int, int>>? _splitMergedCategoryPlaylistsFuture;

  /// Repair old merged category playlists (Ali, 24 Dec 2026):
  /// before title+level identity, converting Food & Drink at A2
  /// and again at B1 produced ONE playlist containing both levels,
  /// shown as a single "A2 · B1" option. That row must become two
  /// options. On refresh (logged-in only, because this writes),
  /// every category-title playlist whose phrases all belong to
  /// that category is normalized to exactly one playlist per
  /// level: links are copied to the per-level target first, only
  /// then is a merged row pruned/deleted, so a failure leaves the
  /// original intact and the next refresh retries idempotently
  /// (existing clean targets are reused). A same-title playlist
  /// containing phrases from other categories is manual and is
  /// never touched. Returns old playlist id -> replacement id.
  Future<Map<int, int>> _splitMergedCategoryPlaylists() {
    final running = _splitMergedCategoryPlaylistsFuture;
    if (running != null) return running;
    final future = _splitMergedCategoryPlaylistsOnce();
    _splitMergedCategoryPlaylistsFuture = future;
    return future.whenComplete(() {
      if (identical(_splitMergedCategoryPlaylistsFuture, future)) {
        _splitMergedCategoryPlaylistsFuture = null;
      }
    });
  }

  Future<Map<int, int>> _splitMergedCategoryPlaylistsOnce() async {
    final replacements = <int, int>{};
    const levelOrder = ['none', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
    List<String> sortLevels(Iterable<String> levels) {
      final sorted = levels.toSet().toList()
        ..sort((a, b) {
          final ai = levelOrder.indexOf(a);
          final bi = levelOrder.indexOf(b);
          return (ai == -1 ? levelOrder.length : ai).compareTo(
            bi == -1 ? levelOrder.length : bi,
          );
        });
      return sorted;
    }

    final categoryTitleById = <int, String>{
      for (final cat in _categories) cat.id: cat.title.trim().toLowerCase(),
    };
    final categoryTitles = categoryTitleById.values.toSet();
    final phraseById = <int, Phrase>{for (final ph in _phrases) ph.id: ph};
    final entriesByTitle = <String, List<_CategoryPlaylistEntry>>{};

    for (final playlist in _playlists) {
      if (isManagerOnlyPlaylist(playlist) && !canManage) continue;
      final titleKey = playlist.title.trim().toLowerCase();
      if (!categoryTitles.contains(titleKey)) continue;
      final ids = (_playlistLinks[playlist.id] ?? const <int>[])
          .toSet()
          .toList();
      final groups = <String, List<int>>{};
      var qualifies = true;
      for (final phraseId in ids) {
        final phrase = phraseById[phraseId];
        if (phrase == null ||
            categoryTitleById[phrase.categoryId] != titleKey) {
          qualifies = false;
          break;
        }
        groups.putIfAbsent(phrase.normalizedLevel, () => []).add(phraseId);
      }
      if (!qualifies) continue;
      entriesByTitle
          .putIfAbsent(titleKey, () => [])
          .add(
            _CategoryPlaylistEntry(
              playlist: playlist,
              ids: ids,
              groups: groups,
              levels: sortLevels(groups.keys),
            ),
          );
    }

    for (final entries in entriesByTitle.values) {
      entries.sort((a, b) => a.playlist.id.compareTo(b.playlist.id));
      final levels = sortLevels(entries.expand((entry) => entry.levels));
      // Already exactly one single-level option per level (or one
      // empty row). A merged row beside a clean/empty row still
      // needs splitting even when the counts happen to match.
      final alreadySplit =
          (levels.isEmpty && entries.length == 1) ||
          (entries.length == levels.length &&
              entries.every((entry) => entry.levels.length == 1));
      if (alreadySplit) continue;

      try {
        final unionByLevel = <String, Set<int>>{
          for (final level in levels) level: <int>{},
        };
        for (final entry in entries) {
          entry.groups.forEach((level, ids) {
            unionByLevel[level]!.addAll(ids);
          });
        }

        final targets = <String?, Playlist>{};
        final reusedIds = <int>{};
        if (levels.isEmpty) {
          targets[null] = entries.first.playlist;
        }
        for (final level in levels) {
          _CategoryPlaylistEntry? clean;
          for (final entry in entries) {
            if (entry.levels.length == 1 && entry.levels.first == level) {
              clean = entry;
              break;
            }
          }
          if (clean != null) {
            targets[level] = clean.playlist;
            continue;
          }
          _CategoryPlaylistEntry? reusable;
          for (final entry in entries) {
            if (!reusedIds.contains(entry.playlist.id) &&
                (entry.levels.length > 1 || entry.levels.isEmpty)) {
              reusable = entry;
              break;
            }
          }
          if (reusable != null) {
            reusedIds.add(reusable.playlist.id);
            targets[level] = reusable.playlist;
            continue;
          }
          var source = entries.first;
          for (final entry in entries) {
            if (entry.playlist.image != null &&
                entry.playlist.image!.isNotEmpty) {
              source = entry;
              break;
            }
          }
          final playlist = await SupabaseService.createPlaylist(
            source.playlist.title,
            source.playlist.image,
          );
          _playlists.insert(0, playlist);
          _playlistLinks[playlist.id] = [];
          targets[level] = playlist;
        }

        // Copy every level's links to its own target before any
        // pruning/deleting, so no phrase can be lost mid-split.
        for (final level in levels) {
          final target = targets[level]!;
          final wanted = unionByLevel[level]!.toList();
          final existing = (_playlistLinks[target.id] ?? const <int>[]).toSet();
          final missing = wanted.where((id) => !existing.contains(id)).toList();
          if (missing.isNotEmpty) {
            await SupabaseService.addPhrasesToPlaylist(missing, target.id);
          }
          _playlistLinks[target.id] = [...existing, ...missing];
        }

        // From here the per-level playlists are complete; map any
        // saved/selected merged row to the selected level's option.
        for (final entry in entries) {
          final replacement =
              targets[_selectedLevel] ??
              (entry.levels.isNotEmpty ? targets[entry.levels.first] : null) ??
              (levels.isNotEmpty ? targets[levels.first] : null) ??
              targets[null];
          if (replacement != null && replacement.id != entry.playlist.id) {
            replacements[entry.playlist.id] = replacement.id;
          }
        }

        final targetIds = targets.values.map((playlist) => playlist.id).toSet();
        for (final entry in entries) {
          if (targetIds.contains(entry.playlist.id)) continue;
          await SupabaseService.deletePlaylist(entry.playlist.id);
          _playlists.removeWhere(
            (playlist) => playlist.id == entry.playlist.id,
          );
          _playlistLinks.remove(entry.playlist.id);
        }
        for (final level in levels) {
          final target = targets[level]!;
          final wanted = unionByLevel[level]!.toList();
          if (reusedIds.contains(target.id)) {
            final wantedSet = wanted.toSet();
            final removeIds = (_playlistLinks[target.id] ?? const <int>[])
                .where((id) => !wantedSet.contains(id))
                .toList();
            if (removeIds.isNotEmpty) {
              await SupabaseService.removePhrasesFromPlaylist(
                removeIds,
                target.id,
              );
            }
          }
          _playlistLinks[target.id] = wanted;
        }
      } catch (e) {
        // Original merged row is still there (copies may already
        // exist); the next logged-in refresh finishes the split.
        debugPrint('Error splitting merged category playlist: $e');
      }
    }

    final selected = _selectedPlaylist;
    if (selected != null && replacements.containsKey(selected.id)) {
      for (final playlist in _playlists) {
        if (playlist.id == replacements[selected.id]) {
          _selectedPlaylist = playlist;
          break;
        }
      }
    }
    if (_playlistBeforeCategory != null &&
        replacements.containsKey(_playlistBeforeCategory)) {
      _playlistBeforeCategory = replacements[_playlistBeforeCategory];
    }
    return replacements;
  }

  /// Level badge for category playlists (Ali, 23 Dec 2026):
  /// converting a category creates a playlist with only the
  /// category title and picture stored on it — no category_id, no
  /// level (playlists table: id/title/image/created_at) — filled
  /// with that category's phrases at the level selected at
  /// conversion time. So the badge derives the level from the
  /// phrases actually in the playlist: a playlist whose title
  /// matches a category (the same identification categoryPlaylist
  /// uses) shows the distinct levels of its phrases, in CEFR
  /// order. A category playlist is ONE level only:
  /// _splitMergedCategoryPlaylists() repairs an old merged row
  /// (e.g. Food & Drink "A2 · B1") into separate A2 and B1
  /// playlists on refresh, so the badge on each cover is a single
  /// level. Several levels can still show for a guest (repair
  /// writes, so it waits for login) or a same-title playlist
  /// containing phrases from other categories, which is treated
  /// as manual and left alone. Manual/empty ones return null.
  String? playlistLevelLabel(Playlist playlist) {
    final title = playlist.title.trim().toLowerCase();
    final isCategoryPlaylist = _categories.any(
      (c) => c.title.trim().toLowerCase() == title,
    );
    if (!isCategoryPlaylist) return null;
    final ids = _visiblePlaylistPhraseIds(playlist.id);
    if (ids.isEmpty) return null;
    // Phrase id -> level, rebuilt only when the phrase list is
    // replaced (local load / refresh), not on every card build.
    if (_levelByPhraseId == null || !identical(_levelCacheSource, _phrases)) {
      _levelCacheSource = _phrases;
      _levelByPhraseId = {for (final ph in _phrases) ph.id: ph.normalizedLevel};
    }
    final levels = <String>{};
    for (final id in ids) {
      final level = _levelByPhraseId![id];
      if (level != null) levels.add(level);
    }
    if (levels.isEmpty) return null;
    const order = ['none', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
    final sorted = levels.toList()
      ..sort((a, b) {
        final ai = order.indexOf(a);
        final bi = order.indexOf(b);
        return (ai == -1 ? order.length : ai) - (bi == -1 ? order.length : bi);
      });
    return sorted.map((l) => l == 'none' ? _s.noneLevel : l).join(' · ');
  }

  // Playlist-membership colouring (Ali, 30 Dec 2026): a word
  // or category already in one of the user's OWN playlists
  // shows its playlist button in the theme active colour, and
  // the containing playlist(s) are coloured in the dropdown.
  // Per-user only: guests get no colouring, and shared/default
  // playlists (incl. the synthesized Greetings one) never count
  // unless the row is actually owned by the signed-in user.
  bool _isOwnPlaylist(Playlist playlist) {
    if (!_isLoggedIn) return false;
    final uid = AuthService.currentUser?.id;
    if (uid != null && playlist.userId == uid) return true;
    // Own rows fetched by user_id; a cached own row may predate
    // the user_id field. Default/shared rows are excluded.
    return playlist.userId == null && !playlist.isDefault;
  }

  /// Ids of the user's own playlists containing [phraseId].
  Set<int> ownPlaylistIdsContainingPhrase(int phraseId) {
    if (!_isLoggedIn) return const {};
    return {
      for (final pl in visiblePlaylists)
        if (_isOwnPlaylist(pl) &&
            _visiblePlaylistPhraseIds(pl.id).contains(phraseId))
          pl.id,
    };
  }

  bool phraseInOwnPlaylist(int phraseId) =>
      ownPlaylistIdsContainingPhrase(phraseId).isNotEmpty;

  /// Ids of the user's own playlists this category (at the
  /// selected level/type, the same set the dropdown adds) is
  /// fully in, plus its own category playlist when one exists
  /// for this level even if some items were later removed.
  Set<int> ownPlaylistIdsContainingCategory(Category category) {
    if (!_isLoggedIn) return const {};
    final ids = <int>{};
    final categoryPl = categoryPlaylist(category);
    if (categoryPl != null && _isOwnPlaylist(categoryPl)) {
      ids.add(categoryPl.id);
    }
    final phraseIds = _categoryPhraseIds(category);
    if (phraseIds.isEmpty) return ids;
    for (final pl in visiblePlaylists) {
      if (!_isOwnPlaylist(pl) || ids.contains(pl.id)) continue;
      final links = _visiblePlaylistPhraseIds(pl.id).toSet();
      if (phraseIds.every(links.contains)) ids.add(pl.id);
    }
    return ids;
  }

  bool categoryInOwnPlaylist(Category category) =>
      ownPlaylistIdsContainingCategory(category).isNotEmpty;

  /// True when this category's own category playlist exists
  /// (top item of the two-part dropdown colours then).
  bool hasOwnCategoryPlaylist(Category category) {
    if (!_isLoggedIn) return false;
    final pl = categoryPlaylist(category);
    return pl != null && _isOwnPlaylist(pl);
  }

  /// Phrases of any playlist (used by the quiz scope picker).
  List<Phrase> phrasesForPlaylist(int playlistId) {
    final ids = _visiblePlaylistPhraseIds(playlistId);
    return _phrases.where((p) => ids.contains(p.id)).toList();
  }

  /// Add phrases to a playlist (used by the quiz for the wrong-answers
  /// playlist). No-ops for phrases already in the playlist.
  Future<void> addPhrasesToPlaylist(List<int> phraseIds, int playlistId) async {
    if (playlistId == greetingsPlaylistId) return;
    if (!_isLoggedIn) {
      showLoginNotice();
      return;
    }
    final ids = _playlistLinks.putIfAbsent(playlistId, () => []);
    var changed = false;
    for (final phraseId in phraseIds) {
      if (ids.contains(phraseId)) continue;
      await SupabaseService.addPhraseToPlaylist(phraseId, playlistId);
      ids.add(phraseId);
      changed = true;
    }
    if (!changed) return;
    await LocalStorageService.savePlaylistLinks(_playlistLinks);
    _applyPlaylistPhrasesFromCache();
    notifyListeners();
  }

  Future<Playlist> createNewPlaylist(String title, File? coverFile) async {
    if (!_isLoggedIn) {
      showLoginNotice();
      throw StateError('login-required');
    }
    _isBusy = true;
    _creatingPlaylist = true;
    notifyListeners();
    try {
      String? remoteImagePath;
      if (coverFile != null) {
        final ext = coverFile.path.split('.').last;
        final name = 'playlist_${DateTime.now().millisecondsSinceEpoch}.$ext';
        remoteImagePath = await SupabaseService.uploadFile(coverFile, name);
      }
      final newPlaylist = await SupabaseService.createPlaylist(
        title,
        remoteImagePath != null
            ? SupabaseService.getPublicUrl(remoteImagePath)
            : null,
      );
      _playlists.insert(0, newPlaylist);
      _playlistLinks[newPlaylist.id] = [];
      // Creating «My New Words» by hand after deleting the
      // ready-made one clears the deletion tombstone: this
      // row is now the user's one (see _ensureMyNewWordsPlaylist).
      final uid = AuthService.currentUser?.id;
      if (uid != null && _isMyNewWordsPlaylist(newPlaylist, uid)) {
        await LocalStorageService.saveSetting('myNewWordsDeleted:$uid', false);
      }
      await LocalStorageService.savePlaylists(_playlists);
      await LocalStorageService.savePlaylistLinks(_playlistLinks);
      await selectPlaylist(newPlaylist, notify: false);
      showNotice(
        _s.playlistCreatedNotice(newPlaylist.title),
        playlist: newPlaylist,
      );
      return newPlaylist;
    } catch (e) {
      debugPrint('Error creating playlist: $e');
      rethrow;
    } finally {
      _isBusy = false;
      _creatingPlaylist = false;
      notifyListeners();
    }
  }

  /// Item 6 (Ali, 18 Dec 2026, fixed same evening): every
  /// category inherently has a playlist (same name, same
  /// picture/icon); the checkbox beside the category switches
  /// that playlist on/off. Checked = the category playlist
  /// exists AND is the active playlist. Checking creates it if
  /// needed and populates it with the category phrases the user
  /// is looking at (selected level + Phrase/Sentence type, the
  /// same filter that shows the category card), syncing in only
  /// missing phrases so re-checking never duplicates. Unchecking
  /// deactivates it and returns to the playlist that was active
  /// before, without deleting the playlist or its phrases.
  Playlist? categoryPlaylist(Category category) {
    final title = category.title.trim().toLowerCase();
    final sameTitle = visiblePlaylists
        .where((pl) => pl.title.trim().toLowerCase() == title)
        .toList();
    // A category converted at A1 and again at B1 is TWO separate
    // playlists (Ali, 24 Dec 2026): identity is title + level,
    // never title alone — matching by title only merged every
    // level's phrases into one playlist. The level is the badge
    // label derived from the phrases inside. An old merged
    // playlist ("A2 · B1") is split into separate per-level
    // playlists on refresh by _splitMergedCategoryPlaylists();
    // if that repair could not run (guest/failed), it matches
    // neither level here and a clean per-level playlist is
    // created instead of topping it up.
    final wanted = _selectedLevel == 'none' ? _s.noneLevel : _selectedLevel;
    for (final pl in sameTitle) {
      if (playlistLevelLabel(pl) == wanted) return pl;
    }
    // A sole same-title playlist with no phrases yet has no
    // label; reuse it instead of creating a duplicate empty one.
    if (sameTitle.length == 1 && playlistLevelLabel(sameTitle.first) == null) {
      return sameTitle.first;
    }
    return null;
  }

  bool isCategoryPlaylistActive(Category category) {
    final pl = categoryPlaylist(category);
    return pl != null && _selectedPlaylist?.id == pl.id;
  }

  Future<void> toggleCategoryPlaylist(Category category) async {
    // Repeat taps on this checkbox while it spins do nothing.
    if (_isBusy || _categoryTogglePending.contains(category.id)) return;
    final title = category.title.trim();
    final levelLabel = _selectedLevel == 'none' ? _s.noneLevel : _selectedLevel;
    final existing = categoryPlaylist(category);

    // Uncheck: deactivate only, keep playlist + phrases. The
    // spinner replaces the tick until the fallback playlist is
    // selected (its phrase fetch included) or that fails.
    if (existing != null && _selectedPlaylist?.id == existing.id) {
      await _withPending(_categoryTogglePending, category.id, () async {
        Playlist? fallback;
        for (final pl in visiblePlaylists) {
          if (pl.id == _playlistBeforeCategory && pl.id != existing.id) {
            fallback = pl;
            break;
          }
        }
        if (fallback == null) {
          for (final pl in visiblePlaylists) {
            if (pl.id != existing.id) {
              fallback = pl;
              break;
            }
          }
        }
        if (fallback != null) {
          await selectPlaylist(fallback, notify: false);
        } else {
          stopPlaying();
          _selectedPlaylist = null;
          _applyPlaylistPhrasesFromCache();
          notifyListeners();
        }
        showNotice(_s.playlistOff(title, levelLabel), playlist: existing);
      });
      return;
    }

    // Checking creates/populates a playlist: guests must log in.
    // (Unchecking above is just switching selection, stays open.)
    if (!_isLoggedIn) {
      showLoginNotice();
      return;
    }

    // Check: remember where to return on uncheck, create if
    // needed, populate/sync, then activate.
    if (_selectedPlaylist != null && _selectedPlaylist!.id != existing?.id) {
      _playlistBeforeCategory = _selectedPlaylist!.id;
    }
    _isBusy = true;
    // Spinner instead of the tick until the playlist is created,
    // populated and active — or the error notice shows and the
    // box returns to unchecked.
    _categoryTogglePending.add(category.id);
    notifyListeners();
    try {
      var playlist = existing;
      if (playlist == null) {
        final image = category.image;
        playlist = await SupabaseService.createPlaylist(
          title,
          image != null && image.isNotEmpty
              ? SupabaseService.getPublicUrl(image)
              : null,
        );
        _playlists.insert(0, playlist);
        _playlistLinks[playlist.id] = [];
      }
      final phraseIds = _phrases
          .where(
            (ph) =>
                ph.categoryId == category.id &&
                _matchesLevel(ph) &&
                _matchesType(ph),
          )
          .map((ph) => ph.id)
          .toList();
      await addPhrasesToPlaylist(phraseIds, playlist.id);
      await LocalStorageService.savePlaylists(_playlists);
      await selectPlaylist(playlist, notify: false);
      showNotice(
        _s.playlistOn(title, levelLabel, phraseIds.length),
        playlist: playlist,
      );
    } catch (e) {
      debugPrint('Error toggling category playlist: $e');
      showNotice(_s.couldNotSwitchPlaylist(title));
    } finally {
      _isBusy = false;
      _categoryTogglePending.remove(category.id);
      notifyListeners();
    }
  }

  /// Category phrases the user is looking at (selected level +
  /// Phrase/Sentence type) — the same set the category toggle
  /// syncs, and the web dropdown adds (Ali, 30 Dec 2026).
  List<int> _categoryPhraseIds(Category category) => _phrases
      .where(
        (ph) =>
            ph.categoryId == category.id &&
            _matchesLevel(ph) &&
            _matchesType(ph),
      )
      .map((ph) => ph.id)
      .toList();

  /// «این دسته را پلی‌لیست کن» (Ali, 30 Dec 2026, web parity):
  /// top part of the category dropdown. Creates a playlist with
  /// the category's exact title and cover and all its current
  /// items; if it already exists for this level, no duplicate —
  /// missing items sync in, it activates, notice says so.
  /// Loading first: the category button spins before any work.
  Future<void> createCategoryPlaylist(Category category) async {
    if (_isBusy || _categoryTogglePending.contains(category.id)) return;
    if (!_isLoggedIn) {
      showLoginNotice();
      return;
    }
    final title = category.title.trim();
    final existing = categoryPlaylist(category);
    _isBusy = true;
    _categoryTogglePending.add(category.id);
    notifyListeners();
    try {
      var playlist = existing;
      if (playlist == null) {
        final image = category.image;
        playlist = await SupabaseService.createPlaylist(
          title,
          image != null && image.isNotEmpty
              ? SupabaseService.getPublicUrl(image)
              : null,
        );
        _playlists.insert(0, playlist);
        _playlistLinks[playlist.id] = [];
      }
      final phraseIds = _categoryPhraseIds(category);
      await addPhrasesToPlaylist(phraseIds, playlist.id);
      await LocalStorageService.savePlaylists(_playlists);
      await selectPlaylist(playlist, notify: false);
      showNotice(
        existing != null
            ? _s.categoryPlaylistExistsNotice(title)
            : _s.categoryPlaylistCreatedNotice(title, phraseIds.length),
        playlist: playlist,
      );
    } catch (e) {
      debugPrint('Error creating category playlist: $e');
      showNotice(_s.couldNotSwitchPlaylist(title), playlist: existing);
    } finally {
      _isBusy = false;
      _categoryTogglePending.remove(category.id);
      notifyListeners();
    }
  }

  /// «افزودن به پلی‌لیست موجود» (Ali, 30 Dec 2026, web parity):
  /// lower part of the category dropdown. Adds the whole
  /// category (current level/type) to the picked playlist,
  /// missing items only; the active playlist is left as-is
  /// unless it is the picked one (then it refreshes in place).
  Future<void> addCategoryToExistingPlaylist(
    Category category,
    Playlist playlist,
  ) async {
    if (_isBusy || _categoryTogglePending.contains(category.id)) return;
    if (!_isLoggedIn) {
      showLoginNotice();
      return;
    }
    _isBusy = true;
    _categoryTogglePending.add(category.id);
    notifyListeners();
    try {
      await addPhrasesToPlaylist(_categoryPhraseIds(category), playlist.id);
      if (_selectedPlaylist?.id == playlist.id) {
        _applyPlaylistPhrasesFromCache();
      }
      showNotice(_s.addedToPlaylistNotice(playlist.title), playlist: playlist);
    } catch (e) {
      debugPrint('Error adding category to playlist: $e');
      showNotice(
        _s.couldNotSwitchPlaylist(category.title.trim()),
        playlist: playlist,
      );
    } finally {
      _isBusy = false;
      _categoryTogglePending.remove(category.id);
      notifyListeners();
    }
  }

  Future<void> deletePlaylist(Playlist playlist) async {
    if (!_isLoggedIn) {
      showLoginNotice();
      return;
    }
    if (_playlistDeletePending.contains(playlist.id)) return;
    _playlistDeletePending.add(playlist.id);
    _isBusy = true;
    notifyListeners();
    try {
      if (playlist.isDefault) {
        // Default playlist: remove from THIS account only,
        // never delete it for everyone (Ali, 27 Dec 2026).
        _hiddenPlaylistIds = {..._hiddenPlaylistIds, playlist.id};
        final uid = AuthService.currentUser?.id;
        if (uid != null) {
          await LocalStorageService.saveSetting(
            'hiddenPlaylists:$uid',
            _hiddenPlaylistIds.toList(),
          );
        }
        try {
          await SupabaseService.hidePlaylistForUser(playlist.id);
        } catch (e) {
          // Table not created yet (SQL pending): the local
          // per-user copy above still keeps it hidden here.
          debugPrint('Hide default playlist (server): $e');
        }
      } else {
        await SupabaseService.deletePlaylist(playlist.id);
        _playlists.removeWhere((p) => p.id == playlist.id);
        // My New Words deleted by its owner stays deleted on
        // this device (see _myNewWordsDeletedByUser): the
        // ready-made playlist must not fight the user by
        // reappearing on the next refresh.
        final uid = AuthService.currentUser?.id;
        if (uid != null && _isMyNewWordsPlaylist(playlist, uid)) {
          await LocalStorageService.saveSetting('myNewWordsDeleted:$uid', true);
        }
      }
      _playlistLinks.remove(playlist.id);
      await LocalStorageService.savePlaylists(_playlists);
      await LocalStorageService.savePlaylistLinks(_playlistLinks);
      if (_selectedPlaylist?.id == playlist.id) {
        _selectedPlaylist = visiblePlaylists.isNotEmpty
            ? visiblePlaylists.first
            : null;
        if (_selectedPlaylist != null) {
          LocalStorageService.saveSetting(
            'selectedPlaylistId',
            _selectedPlaylist!.id,
          );
        }
      }
      _applyPlaylistPhrasesFromCache();
      showNotice(
        playlist.isDefault ? _s.removedFromAccount : _s.playlistDeleted,
        playlist: playlist,
      );
    } catch (e) {
      debugPrint('Error deleting playlist: $e');
    } finally {
      _isBusy = false;
      _playlistDeletePending.remove(playlist.id);
      notifyListeners();
    }
  }

  /// Remove one word from one playlist (Ali, 28 Dec 2026,
  /// playlists-page card delete button). Own playlist: the
  /// phrase_playlist link row is deleted. Default playlist:
  /// the word is hidden for this account only (see
  /// [_hiddenPlaylistPhraseIds]) — never deleted for everyone
  /// and the word itself is never deleted. Guests get the
  /// login notice. On error the card stays and a notice shows.
  Future<bool> removePhraseFromPlaylist(
    Phrase phrase,
    Playlist playlist,
  ) async {
    if (!_isLoggedIn) {
      showLoginNotice();
      return false;
    }
    if (_phraseTogglePending.contains(phrase.id)) return false;
    _phraseTogglePending.add(phrase.id);
    notifyListeners();
    try {
      if (playlist.isDefault) {
        _hiddenPlaylistPhraseIds
            .putIfAbsent(playlist.id, () => {})
            .add(phrase.id);
        final uid = AuthService.currentUser?.id;
        if (uid != null) {
          await LocalStorageService.saveSetting('hiddenPlaylistPhrases:$uid', [
            for (final entry in _hiddenPlaylistPhraseIds.entries)
              for (final phraseId in entry.value) '${entry.key}:$phraseId',
          ]);
        }
        if (playlist.id == greetingsPlaylistId) {
          _syncGreetingsPlaylistLinks();
        }
      } else {
        await SupabaseService.removePhraseFromPlaylist(phrase.id, playlist.id);
        _playlistLinks[playlist.id]?.remove(phrase.id);
        await LocalStorageService.savePlaylistLinks(_playlistLinks);
      }
      _applyPlaylistPhrasesFromCache();
      showNotice(_s.removedFromPlaylist(playlist.title), playlist: playlist);
      return true;
    } catch (e) {
      debugPrint('Error removing phrase from playlist: $e');
      showNotice(
        _s.couldNotRemoveFromPlaylist(playlist.title),
        playlist: playlist,
      );
      return false;
    } finally {
      _phraseTogglePending.remove(phrase.id);
      notifyListeners();
    }
  }

  Future<void> togglePhraseInPlaylist(Phrase phrase) async {
    if (!_isLoggedIn) {
      showLoginNotice();
      return;
    }
    final playlist = _selectedPlaylist;
    if (playlist == null) {
      showNotice(_s.selectPlaylistFirst);
      return;
    }
    if (playlist.id == greetingsPlaylistId) {
      showNotice(_s.defaultPlaylistUnchangeable);
      return;
    }
    // Repeat taps on this card's check while it spins do nothing.
    if (_phraseTogglePending.contains(phrase.id)) return;
    final isChecked = _phraseCheckStates[phrase.id] ?? false;
    _phraseTogglePending.add(phrase.id);
    notifyListeners();
    try {
      if (isChecked) {
        await SupabaseService.removePhraseFromPlaylist(phrase.id, playlist.id);
        _playlistLinks[playlist.id]?.remove(phrase.id);
      } else {
        await SupabaseService.addPhraseToPlaylist(phrase.id, playlist.id);
        _playlistLinks.putIfAbsent(playlist.id, () => []);
        if (!_playlistLinks[playlist.id]!.contains(phrase.id)) {
          _playlistLinks[playlist.id]!.add(phrase.id);
        }
      }
      await LocalStorageService.savePlaylistLinks(_playlistLinks);
      _applyPlaylistPhrasesFromCache();
      showNotice(
        isChecked
            ? _s.removedFromPlaylist(playlist.title)
            : _s.addedToPlaylist(playlist.title),
        playlist: playlist,
      );
    } catch (e) {
      debugPrint('Error toggling phrase in playlist: $e');
      showNotice(_s.couldNotUpdatePlaylist(playlist.title), playlist: playlist);
    } finally {
      // Success: the check now shows its new state. Error: the
      // link was never changed locally, so the old state returns.
      _phraseTogglePending.remove(phrase.id);
      notifyListeners();
    }
  }

  void toggleRandom() {
    _isRandom = !_isRandom;
    LocalStorageService.saveSetting('isRandom', _isRandom);
    showNotice(_isRandom ? _s.randomOn : _s.randomOff);
  }

  void togglePlay() {
    if (_userPaused && _isAutoplay) {
      resumeFromMedia();
    } else if (_isAutoplay) {
      stopPlaying();
    } else {
      start();
    }
  }

  void pauseFromMedia() {
    if (!_isAutoplay && !_audioPlayer.playing) return;
    _userPaused = true;
    _isPlaying = false;
    _audioPlayer.pause();
    notifyListeners();
  }

  void resumeFromMedia() {
    if (_playlistPhrases.isEmpty) {
      showNotice(_s.listEmptyAddPhrases);
      return;
    }
    if (_isAutoplay) {
      _userPaused = false;
      _pausedForCall = false;
      _isPlaying = true;
      _activateAudioSession();
      _audioPlayer.play();
      notifyListeners();
      return;
    }
    start();
  }

  void start() {
    if (_playlistPhrases.isEmpty) {
      showNotice(_s.listEmptyAddPhrases);
      return;
    }
    _isAutoplay = true;
    _isPlaying = true;
    _pausedForCall = false;
    _userPaused = false;
    _clearManualLoading();
    _playToken++;
    _phraseCounter ??= 0;
    _publishCurrentMediaItem();
    notifyListeners();
    _startKeepAlive();
    _startAutoplayQueue(playMainOnlyFirst: false);
  }

  void stopPlaying() {
    _isAutoplay = false;
    _isPlaying = false;
    _pausedForCall = false;
    _userPaused = false;
    _isSecondVoicePlaying = false;
    _manualPhraseId = null;
    _manualIsSecond = false;
    _secondVoicePhraseId = null;
    _secondVoicePaused = false;
    _englishVoicePaused = false;
    _clearManualLoading();
    _playToken++;
    _keepAliveTimer?.cancel();
    _queueClips.clear();
    _nextPhraseToEnqueue = null;
    _audioPlayer.stop();
    notifyListeners();
  }

  int _pickRandomPhraseIndex([int? fromIndex]) {
    final total = _playlistPhrases.length;
    if (total <= 1) return 0;
    final current = fromIndex ?? _phraseCounter;
    if (current == null || current < 0 || current >= total) {
      return Random().nextInt(total);
    }
    final index = Random().nextInt(total - 1);
    return index >= current ? index + 1 : index;
  }

  int _nextPhraseIndex(int current) {
    if (_playlistPhrases.isEmpty) return 0;
    if (_isRandom) return _pickRandomPhraseIndex(current);
    return (current + 1) % _playlistPhrases.length;
  }

  int _previousPhraseIndex(int current) {
    if (_playlistPhrases.isEmpty) return 0;
    if (_isRandom) return _pickRandomPhraseIndex(current);
    return current <= 0 ? _playlistPhrases.length - 1 : current - 1;
  }

  void goToNext({bool playMain = false}) {
    if (_playlistPhrases.isEmpty) {
      showNotice(_s.listEmptyAddPhrases);
      return;
    }
    _playToken++;
    _userPaused = false;
    _phraseCounter = _nextPhraseIndex(_phraseCounter ?? 0);
    _publishCurrentMediaItem();
    notifyListeners();
    if (_isAutoplay) {
      _startAutoplayQueue(playMainOnlyFirst: playMain);
    } else {
      _playVoice(playMainOnly: playMain);
    }
  }

  void goToPrevious({bool playMain = false}) {
    if (_playlistPhrases.isEmpty) {
      showNotice(_s.listEmptyAddPhrases);
      return;
    }
    _playToken++;
    _userPaused = false;
    _phraseCounter = _previousPhraseIndex(_phraseCounter ?? 0);
    _publishCurrentMediaItem();
    notifyListeners();
    if (_isAutoplay) {
      _startAutoplayQueue(playMainOnlyFirst: playMain);
    } else {
      _playVoice(playMainOnly: playMain);
    }
  }

  Future<void> _startAutoplayQueue({required bool playMainOnlyFirst}) async {
    final currentToken = _playToken;
    await _ensureSilenceFiles();
    await _activateAudioSession();
    if (currentToken != _playToken || !_isAutoplay) return;

    final startIndex = _phraseCounter ?? 0;
    if (startIndex >= 0 && startIndex < _playlistPhrases.length) {
      await _prefetchPhraseVoices(_playlistPhrases[startIndex]);
    }
    if (currentToken != _playToken || !_isAutoplay) return;
    final built = _buildAutoplayQueue(
      startPhraseIndex: startIndex,
      playMainOnlyFirst: playMainOnlyFirst,
    );
    if (currentToken != _playToken || !_isAutoplay) return;
    if (built.sources.isEmpty) {
      showNotice(_s.noVoiceAvailable);
      return;
    }

    _queueClips
      ..clear()
      ..addAll(built.clips);
    _nextPhraseToEnqueue = built.nextPhraseIndex;
    _applyQueuedClip(built.clips.first);

    try {
      await _audioPlayer.setAudioSources(built.sources, preload: true);
      if (currentToken != _playToken || !_isAutoplay) return;
      await _audioPlayer.play();
      unawaited(_prefetchAround(_nextPhraseToEnqueue ?? startIndex));
    } catch (e) {
      debugPrint('Error starting autoplay queue: $e');
      showNotice(_s.noVoiceAvailable);
    }
  }

  _BuiltQueue _buildAutoplayQueue({
    required int startPhraseIndex,
    required bool playMainOnlyFirst,
    int targetSources = 32,
  }) {
    final sources = <AudioSource>[];
    final clips = <_QueuedClip>[];
    var phraseIndex = startPhraseIndex;
    var skipSecond = playMainOnlyFirst;
    var nextIndex = startPhraseIndex;
    final seenSkips = <int>{};

    while (sources.length < targetSources) {
      final phrase = _playlistPhrases[phraseIndex];
      // Effective total loop (user's own, else normalized
      // default) is always >= 1, so no phrase is skipped here.
      if (effectiveTotalLoop(phrase) <= 0) {
        if (!seenSkips.add(phraseIndex) &&
            seenSkips.length >= _playlistPhrases.length) {
          break;
        }
        phraseIndex = _nextPhraseIndex(phraseIndex);
        skipSecond = false;
        continue;
      }
      seenSkips.clear();
      _appendPhraseVisit(
        sources: sources,
        clips: clips,
        phraseIndex: phraseIndex,
        skipSecondVoice: skipSecond,
      );
      nextIndex = _nextPhraseIndex(phraseIndex);
      phraseIndex = nextIndex;
      skipSecond = false;
      if (_playlistPhrases.isEmpty) break;
    }

    return _BuiltQueue(
      sources: sources,
      clips: clips,
      nextPhraseIndex: nextIndex,
    );
  }

  void _appendPhraseVisit({
    required List<AudioSource> sources,
    required List<_QueuedClip> clips,
    required int phraseIndex,
    required bool skipSecondVoice,
  }) {
    final phrase = _playlistPhrases[phraseIndex];
    // Per-user loops: English main_loop times per cycle,
    // Persian voice as before (once per cycle), whole cycle
    // total_loop times. Guests get the phrase defaults.
    final repeat = effectiveTotalLoop(phrase);
    final firstRepeat = effectiveMainLoop(phrase);
    final hasSecond =
        phrase.voiceSecond != null && phrase.voiceSecond!.isNotEmpty;
    final hasMain = phrase.voice != null && phrase.voice!.isNotEmpty;

    bool appendFullCycle() {
      if (hasSecond) {
        _appendVoice(sources, clips, phrase, phraseIndex, isSecond: true);
      }
      if (hasMain) {
        for (var i = 0; i < firstRepeat; i++) {
          _appendVoice(sources, clips, phrase, phraseIndex, isSecond: false);
        }
        return true;
      }
      if (!hasSecond) {
        _appendMissingVoiceGap(sources, clips, phrase, phraseIndex);
      } else {
        _appendMissingVoiceGap(sources, clips, phrase, phraseIndex);
      }
      return false;
    }

    if (skipSecondVoice) {
      if (hasMain) {
        for (var i = 0; i < firstRepeat; i++) {
          _appendVoice(sources, clips, phrase, phraseIndex, isSecond: false);
        }
        for (var r = 1; r < repeat; r++) {
          if (!appendFullCycle()) return;
        }
      } else {
        _appendMissingVoiceGap(sources, clips, phrase, phraseIndex);
      }
      return;
    }

    for (var r = 0; r < repeat; r++) {
      if (!appendFullCycle()) return;
    }
  }

  void _appendVoice(
    List<AudioSource> sources,
    List<_QueuedClip> clips,
    Phrase phrase,
    int phraseIndex, {
    required bool isSecond,
  }) {
    final clip = _QueuedClip(phraseIndex: phraseIndex, isSecondVoice: isSecond);
    final item = _mediaItemFor(phrase, isSecond: isSecond);
    sources.add(_voiceSource(phrase, isSecond: isSecond, tag: item));
    clips.add(clip);
    sources.add(_gapSource(item, long: false));
    clips.add(clip);
  }

  void _appendMissingVoiceGap(
    List<AudioSource> sources,
    List<_QueuedClip> clips,
    Phrase phrase,
    int phraseIndex,
  ) {
    final clip = _QueuedClip(
      phraseIndex: phraseIndex,
      isSecondVoice: false,
      isMissingVoice: true,
    );
    sources.add(_gapSource(_mediaItemFor(phrase, isSecond: false), long: true));
    clips.add(clip);
  }

  AudioSource _voiceSource(
    Phrase phrase, {
    required bool isSecond,
    required MediaItem tag,
  }) {
    final key = isSecond ? phrase.voiceSecond : phrase.voice;
    final cached = _voiceFileCache[key];
    if (cached != null) {
      return AudioSource.file(cached, tag: tag);
    }
    return AudioSource.uri(
      Uri.parse(SupabaseService.getPublicUrl(key!)),
      tag: tag,
    );
  }

  AudioSource _gapSource(MediaItem tag, {required bool long}) {
    final duration = long
        ? const Duration(seconds: 3)
        : const Duration(milliseconds: 1700);
    if (Platform.isAndroid) {
      return SilenceAudioSource(duration: duration, tag: tag);
    }
    final path = long ? _gapLongPath : _gapShortPath;
    return AudioSource.file(path!, tag: tag);
  }

  MediaItem _mediaItemFor(Phrase phrase, {required bool isSecond}) {
    _mediaSeq++;
    return MediaItem(
      id: '${phrase.id}_${isSecond ? 'v2' : 'v1'}_$_mediaSeq',
      title: phrase.phrase,
      album: _selectedPlaylist?.title ?? 'Memorize',
      artist: _selectedPlaylist?.title ?? 'Memorize',
      artUri: _artUriFor(phrase),
      playable: true,
    );
  }

  void _onPlayerIndex(int? index) {
    if (!_isAutoplay || index == null) return;
    if (index < 0 || index >= _queueClips.length) return;
    _applyQueuedClip(_queueClips[index]);
    _maybeRefillQueue(index);
  }

  void _applyQueuedClip(_QueuedClip clip) {
    if (clip.phraseIndex < 0 || clip.phraseIndex >= _playlistPhrases.length)
      return;
    final changed =
        _phraseCounter != clip.phraseIndex ||
        _isSecondVoicePlaying != clip.isSecondVoice;
    _phraseCounter = clip.phraseIndex;
    _isSecondVoicePlaying = clip.isSecondVoice;
    _isPlaying = true;
    if (clip.isMissingVoice) {
      showNotice(_s.noVoiceAvailable);
    }
    if (changed) {
      _publishCurrentMediaItem(isSecond: clip.isSecondVoice);
      notifyListeners();
    }
  }

  Future<void> _maybeRefillQueue(int currentIndex) async {
    if (!_isAutoplay || _isRefillingQueue) return;
    final remaining = _queueClips.length - currentIndex;
    if (remaining > 12) return;
    final nextIndex = _nextPhraseToEnqueue;
    if (nextIndex == null) return;

    _isRefillingQueue = true;
    try {
      await _prefetchAround(nextIndex);
      if (!_isAutoplay) return;
      final built = _buildAutoplayQueue(
        startPhraseIndex: nextIndex,
        playMainOnlyFirst: false,
        targetSources: 32,
      );
      if (!_isAutoplay || built.sources.isEmpty) return;
      _queueClips.addAll(built.clips);
      _nextPhraseToEnqueue = built.nextPhraseIndex;
      await _audioPlayer.addAudioSources(built.sources);
    } catch (e) {
      debugPrint('Error refilling audio queue: $e');
    } finally {
      _isRefillingQueue = false;
    }
  }

  Future<void> _playVoice({required bool playMainOnly}) async {
    if (_phraseCounter == null || _playlistPhrases.isEmpty) return;
    final currentPhrase = _playlistPhrases[_phraseCounter!];
    if (effectiveTotalLoop(currentPhrase) <= 0) {
      if (_isAutoplay) goToNext();
      return;
    }

    final currentToken = _playToken;
    _isPlaying = true;
    _clearManualLoading();
    _manualPhraseId = currentPhrase.id;
    _manualIsSecond =
        !playMainOnly &&
        currentPhrase.voiceSecond != null &&
        currentPhrase.voiceSecond!.isNotEmpty;
    _secondVoicePhraseId = _manualIsSecond ? currentPhrase.id : null;
    _secondVoicePaused = false;
    _englishVoicePaused = false;
    notifyListeners();

    try {
      await _activateAudioSession();
      if (!playMainOnly &&
          currentPhrase.voiceSecond != null &&
          currentPhrase.voiceSecond!.isNotEmpty) {
        _isSecondVoicePlaying = true;
        notifyListeners();
        await _setAndPlay(currentPhrase, isSecond: true);
        if (currentToken != _playToken) return;
      } else if (currentPhrase.voice != null &&
          currentPhrase.voice!.isNotEmpty) {
        _isSecondVoicePlaying = false;
        notifyListeners();
        await _setAndPlay(currentPhrase, isSecond: false);
        if (currentToken != _playToken) return;
      } else {
        showNotice(_s.noVoiceAvailable);
        _isPlaying = false;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error playing audio: $e');
      showNotice(_s.noVoiceAvailable);
      _isPlaying = false;
      notifyListeners();
    }
  }

  void _handleAudioCompleted() {
    if (!_isAutoplay) {
      _isPlaying = false;
      _isSecondVoicePlaying = false;
      _clearManualLoading();
      _manualPhraseId = null;
      _manualIsSecond = false;
      _secondVoicePhraseId = null;
      _secondVoicePaused = false;
      _englishVoicePaused = false;
      notifyListeners();
      return;
    }
    if (_restartingQueue || _playlistPhrases.isEmpty) return;
    _restartingQueue = true;
    _continueAfterQueueEnded().whenComplete(() {
      _restartingQueue = false;
    });
  }

  Future<void> _continueAfterQueueEnded() async {
    if (!_isAutoplay) return;
    await _maybeRefillQueue(_audioPlayer.currentIndex ?? 0);
    if (!_isAutoplay) return;
    if (_audioPlayer.processingState != ProcessingState.completed &&
        _audioPlayer.processingState != ProcessingState.idle) {
      await _audioPlayer.play();
      return;
    }
    final continueFrom =
        _nextPhraseToEnqueue ?? _nextPhraseIndex(_phraseCounter ?? 0);
    _phraseCounter = continueFrom;
    await _startAutoplayQueue(playMainOnlyFirst: false);
  }

  Future<void> playPhraseVoiceManually(
    Phrase phrase, {
    bool isSecond = false,
  }) async {
    _isAutoplay = false;
    _playToken++;
    _queueClips.clear();
    _isSecondVoicePlaying = isSecond;
    _manualPhraseId = phrase.id;
    _manualIsSecond = isSecond;
    _secondVoicePhraseId = isSecond ? phrase.id : null;
    _secondVoicePaused = false;
    _englishVoicePaused = false;
    _isPlaying = true;
    // Spinner on this card's tapped button until sound starts.
    // A newer tap bumps the token, so this attempt can no longer
    // clear (or keep) another card's spinner.
    _beginManualLoading(phrase, isSecond: isSecond);
    final loadToken = _manualLoadToken;
    notifyListeners();
    final audioUrl = isSecond ? phrase.voiceSecond : phrase.voice;
    if (audioUrl == null || audioUrl.isEmpty) {
      _clearManualLoading(token: loadToken);
      showNotice(_s.noVoiceAvailable);
      _isPlaying = false;
      _isSecondVoicePlaying = false;
      _manualPhraseId = null;
      _secondVoicePhraseId = null;
      notifyListeners();
      return;
    }
    try {
      await _activateAudioSession();
      // Card playback respects the effective loops: the English
      // voice plays main_loop x total_loop times (the Persian
      // button keeps playing its voice once, as before). A new
      // tap, skip or stop rebuilds/clears the queue, so the
      // counters always restart from the beginning.
      final repeatCount = isSecond
          ? 1
          : effectiveMainLoop(phrase) * effectiveTotalLoop(phrase);
      if (repeatCount > 1) await _ensureSilenceFiles();
      await _setAndPlay(phrase, isSecond: isSecond, repeatCount: repeatCount);
      // _setAndPlay returns when playback ends/pauses; the
      // ready+playing event normally cleared the spinner long
      // before, this is the safety net.
      _clearManualLoading(token: loadToken);
    } catch (e) {
      debugPrint('Error playing manual voice: $e');
      _clearManualLoading(token: loadToken);
      if (loadToken != _manualLoadToken) return;
      showNotice(_s.noVoiceAvailable);
      _isPlaying = false;
      _isSecondVoicePlaying = false;
      _manualPhraseId = null;
      _secondVoicePhraseId = null;
      notifyListeners();
    }
  }

  void _publishCurrentMediaItem({bool isSecond = false}) {
    final phrase = currentPhrase;
    if (phrase == null) return;
    MemorizeAudioHandler.instance?.setCurrentMediaItem(
      MediaItem(
        id: 'phrase_${phrase.id}',
        title: phrase.phrase,
        album: _selectedPlaylist?.title ?? 'Memorize',
        artist: _selectedPlaylist?.title ?? 'Memorize',
        artUri: _artUriFor(phrase),
        playable: true,
      ),
    );
  }

  void skipToNextPhrase() {
    _userPaused = false;
    if (_isAutoplay && _seekToRelativePhrase(1)) {
      _audioPlayer.play();
      return;
    }
    goToNext(playMain: true);
  }

  void skipToPreviousPhrase() {
    _userPaused = false;
    if (_isAutoplay && _seekToRelativePhrase(-1)) {
      _audioPlayer.play();
      return;
    }
    goToPrevious(playMain: true);
  }

  bool _seekToRelativePhrase(int direction) {
    final current = _audioPlayer.currentIndex;
    if (current == null || current < 0 || current >= _queueClips.length) {
      return false;
    }
    final currentPhraseIndex = _queueClips[current].phraseIndex;
    if (direction > 0) {
      for (var i = current + 1; i < _queueClips.length; i++) {
        if (_queueClips[i].phraseIndex != currentPhraseIndex) {
          _audioPlayer.seek(Duration.zero, index: i);
          return true;
        }
      }
      return false;
    }
    int? previousPhraseIndex;
    for (var i = current - 1; i >= 0; i--) {
      if (_queueClips[i].phraseIndex != currentPhraseIndex) {
        previousPhraseIndex = _queueClips[i].phraseIndex;
        break;
      }
    }
    if (previousPhraseIndex == null) return false;
    for (var i = 0; i <= current; i++) {
      if (_queueClips[i].phraseIndex == previousPhraseIndex) {
        _audioPlayer.seek(Duration.zero, index: i);
        return true;
      }
    }
    return false;
  }

  Uri? _artUriFor(Phrase phrase) {
    if (phrase.picture != null && phrase.picture!.isNotEmpty) {
      return Uri.parse(SupabaseService.getPublicUrl(phrase.picture));
    }
    final cover = _selectedPlaylist?.image;
    if (cover != null && cover.isNotEmpty) {
      return Uri.parse(SupabaseService.getPublicUrl(cover));
    }
    return null;
  }

  Future<void> _prefetchAround(int startIndex) async {
    if (_playlistPhrases.isEmpty) return;
    var index = startIndex;
    for (var i = 0; i < 5; i++) {
      if (index < 0 || index >= _playlistPhrases.length) break;
      await _prefetchPhraseVoices(_playlistPhrases[index]);
      index = _nextPhraseIndex(index);
    }
  }

  Future<void> _prefetchPhraseVoices(Phrase phrase) async {
    await _cacheVoiceKey(phrase.voice);
    await _cacheVoiceKey(phrase.voiceSecond);
  }

  Future<void> _cacheVoiceKey(String? key) async {
    if (key == null || key.isEmpty || _voiceFileCache.containsKey(key)) return;
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/voice_${key.hashCode.toRadixString(16)}.m4a',
      );
      if (!await file.exists() || await file.length() == 0) {
        final client = HttpClient();
        try {
          final request = await client.getUrl(
            Uri.parse(SupabaseService.getPublicUrl(key)),
          );
          final response = await request.close();
          if (response.statusCode >= 400) return;
          await file.writeAsBytes(
            await consolidateHttpClientResponseBytes(response),
            flush: true,
          );
        } finally {
          client.close(force: true);
        }
      }
      if (await file.exists() && await file.length() > 0) {
        _voiceFileCache[key] = file.path;
      }
    } catch (e) {
      debugPrint('Voice cache failed: $e');
    }
  }

  Future<void> _setAndPlay(
    Phrase phrase, {
    required bool isSecond,
    int repeatCount = 1,
  }) async {
    final key = isSecond ? phrase.voiceSecond : phrase.voice;
    if (key == null || key.isEmpty) return;
    final sources = <AudioSource>[];
    for (var i = 0; i < repeatCount; i++) {
      final tag = _mediaItemFor(phrase, isSecond: isSecond);
      if (i > 0) {
        // Same breathing gap as the autoplay queue between
        // repeats (never after the last one).
        sources.add(_gapSource(tag, long: false));
      }
      sources.add(_voiceSource(phrase, isSecond: isSecond, tag: tag));
    }
    await _audioPlayer.setAudioSources(sources);
    await _audioPlayer.play();
  }

  Future<void> _ensureSilenceFiles() async {
    if (_gapShortPath != null && _gapLongPath != null) return;
    final dir = await getTemporaryDirectory();
    final shortFile = File('${dir.path}/memorize_gap_1700.wav');
    final longFile = File('${dir.path}/memorize_gap_3000.wav');
    if (!await shortFile.exists()) {
      await shortFile.writeAsBytes(
        _nearSilentWav(const Duration(milliseconds: 1700)),
      );
    }
    if (!await longFile.exists()) {
      await longFile.writeAsBytes(_nearSilentWav(const Duration(seconds: 3)));
    }
    _gapShortPath = shortFile.path;
    _gapLongPath = longFile.path;
  }
}

class _QueuedClip {
  final int phraseIndex;
  final bool isSecondVoice;
  final bool isMissingVoice;

  const _QueuedClip({
    required this.phraseIndex,
    required this.isSecondVoice,
    this.isMissingVoice = false,
  });
}

class _BuiltQueue {
  final List<AudioSource> sources;
  final List<_QueuedClip> clips;
  final int nextPhraseIndex;

  const _BuiltQueue({
    required this.sources,
    required this.clips,
    required this.nextPhraseIndex,
  });
}

Uint8List _nearSilentWav(Duration duration, {int sampleRate = 8000}) {
  final numSamples = (sampleRate * duration.inMilliseconds / 1000)
      .round()
      .clamp(1, 1000000);
  final dataSize = numSamples * 2;
  final bytes = ByteData(44 + dataSize);
  void writeString(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  writeString(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  writeString(8, 'WAVE');
  writeString(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  writeString(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);
  for (var i = 0; i < numSamples; i++) {
    final sample = (sin(2 * pi * 20 * i / sampleRate) * 3).round();
    bytes.setInt16(44 + i * 2, sample, Endian.little);
  }
  return bytes.buffer.asUint8List();
}
