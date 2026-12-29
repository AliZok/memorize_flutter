import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/phrase.dart';
import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../services/quiz_history_service.dart';
import '../services/quiz_progress_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/hover_select.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/page_title.dart';
import '../widgets/playlist_thumb.dart';
import '../widgets/quiz_history_chart.dart';
import '../widgets/slide_routes.dart';
import 'login_screen.dart';
import '../widgets/fa_text.dart';

// Learner profile (Ali, 22 Dec 2026): who is signed in, their role,
// current level, playlists, personal repeat settings and quiz
// progress. UI text follows the text-language setting (fa default;
// layout stays LTR, only Persian sentences right-aligned).
// No admin functionality lives in the app — admin stays web-only.
class ProfileScreen extends StatefulWidget {
  /// Bottom-nav taps other than Profile: pop back to the
  /// player, which opens that destination (Ali, 24 Dec 2026).
  final ValueChanged<int>? onNavigate;

  const ProfileScreen({super.key, this.onNavigate});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loading = true;
  // Bottom nav floats away on empty-space tap (Ali, 25 Dec 2026).
  bool _navVisible = true;
  bool _signingOut = false;
  String? _role;
  String? _memberSince;
  int _repeatCount = 0;
  int _streak = 0;
  int _practiced = 0;
  int _learned = 0;
  int _due = 0;
  Map<int, int> _playlistCounts = {};
  List<QuizHistoryEntry> _quizHistory = [];

  @override
  void initState() {
    super.initState();
    // Loading first (Ali, 21 Dec 2026): the loading state is the
    // first frame; data work starts only after it has painted.
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    final app = context.read<AppProvider>();
    final user = auth.user;
    try {
      final results = await Future.wait<dynamic>([
        AuthService.getMyProfile().catchError((_) => null),
        SupabaseService.getAllPhrasePlaylistLinks().catchError((_) => []),
        // Oxford-only counts (Ali, 25 Dec 2026): every stat below
        // is intersected with the Oxford phrase ids, so links,
        // repeat settings and old quiz progress for deactivated
        // extras never inflate a profile number. The provider
        // list is already Oxford-only; fetch it directly only if
        // the first refresh has not landed yet (e.g. the old
        // pre-Oxford cache was dropped and is still reloading).
        app.phrases.isEmpty
            ? SupabaseService.getAllPhrases().catchError((_) => <Phrase>[])
            : Future.value(app.phrases),
        user == null
            ? Future.value([])
            : SupabaseService.getUserPhraseRepeats(
                user.id,
              ).catchError((_) => []),
        QuizProgressService.loadProgress(),
      ]);
      if (!mounted) return;
      final profile = results[0] as Map<String, dynamic>?;
      final links = results[1] as List;
      final oxfordIds = {
        for (final phrase in List<Phrase>.from(results[2] as List)) phrase.id,
      };
      final repeats = results[3] as List;
      final progress = results[4] as Map<String, dynamic>;
      final allProgress = (progress['phrases'] as Map?) ?? {};
      final phrases = {
        for (final entry in allProgress.entries)
          if (oxfordIds.contains(int.tryParse('${entry.key}')))
            entry.key: entry.value,
      };
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final counts = <int, int>{};
      for (final link in links) {
        final phraseId = link['phrase_id'] is int
            ? link['phrase_id'] as int
            : int.tryParse('${link['phrase_id']}');
        if (!oxfordIds.contains(phraseId)) continue;
        final id = link['playlist_id'];
        final playlistId = id is int ? id : int.tryParse('$id');
        if (playlistId != null)
          counts[playlistId] = (counts[playlistId] ?? 0) + 1;
      }
      setState(() {
        _role = profile?['role'] as String?;
        final created = profile?['created_at'] as String? ?? user?.createdAt;
        final date = created == null ? null : DateTime.tryParse(created);
        _memberSince = date == null
            ? null
            : '${date.day}/${date.month}/${date.year}';
        _playlistCounts = counts;
        _quizHistory = QuizHistoryService.load();
        _repeatCount = repeats.where((row) {
          final phraseId = row['phrase_id'] is int
              ? row['phrase_id'] as int
              : int.tryParse('${row['phrase_id']}');
          return oxfordIds.contains(phraseId);
        }).length;
        _streak = progress['streak'] as int? ?? 0;
        _practiced = phrases.length;
        _learned = phrases.values
            .where((p) => p is Map && p['status'] == 'learned')
            .length;
        _due = phrases.values.where((p) {
          if (p is! Map) return false;
          final next = p['nextReviewDate'] as String?;
          return next == null || next.substring(0, 10).compareTo(today) <= 0;
        }).length;
      });
    } catch (_) {
      // Keep the identity/level already known from providers; the
      // stats simply stay at zero if a fetch fails.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await context.read<AuthProvider>().signOut();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(slideUpRoute(const LoginScreen()));
    } catch (_) {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final language = context.watch<LanguageService>();
    final s = S(language.isFa);
    final app = context.watch<AppProvider>();
    final user = auth.user;
    final email = user?.email ?? '';
    final metadata = user?.userMetadata ?? const {};
    final name =
        (metadata['full_name'] ?? metadata['name']) as String? ??
        (email.contains('@') ? email.split('@').first : 'Learner');
    final avatarUrl =
        (metadata['avatar_url'] ?? metadata['picture']) as String?;
    final roleLabel = _role == 'boss'
        ? 'Boss'
        : _role == 'admin'
        ? 'Admin'
        : s.learner;
    final playlistWords = _playlistCounts.values.fold<int>(
      0,
      (sum, count) => sum + count,
    );

    return Scaffold(
      // Profile palette (Ali, 30 Dec 2026, web parity):
      // turquoise/sky/teal, NO purple — gradient painted
      // behind the body below.
      backgroundColor: const Color(0xFFD9F7F3),
      // Bottom nav only — log out is NOT pinned here any
      // more (Ali, 28 Dec 2026); it sits at the very end of
      // the profile scroll, seen after scrolling down.
      bottomNavigationBar: CollapsibleMobileBottomNav(
        visible: _navVisible,
        child: MobileBottomNav(
          activeIndex: 4,
          isLoggedIn: auth.isLoggedIn,
          onTap: (index) {
            if (index == 4) return;
            Navigator.of(context).pop();
            widget.onNavigate?.call(index);
          },
        ),
      ),
      appBar: AppBar(
        // No back/close button (Ali, 25 Dec 2026): every page
        // lives in the bottom nav now.
        automaticallyImplyLeading: false,
        backgroundColor: AppColors.secondary,
        foregroundColor: AppColors.navy,
        elevation: 0,
        // Centred page title, like every page (Ali, 26 Dec
        // 2026).
        centerTitle: true,
        actions: [
          // Close button like the other pages (Ali, 30 Dec
          // 2026, web .close-upload): pink translucent square,
          // radius 10, top-right corner.
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Material(
              color: AppColors.closePink,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(Icons.close, color: Color(0xFF0B307B)),
                ),
              ),
            ),
          ),
        ],
        title: FaText(
          s.myProfile,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0, 0.42, 1],
            colors: [Color(0xFFD9F7F3), Color(0xFFE1F5FE), Color(0xFFCFFAFE)],
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _navVisible = !_navVisible),
          child: Column(
            children: [
              if (_loading) const LoadingProgressBar(),
              // Page shows immediately with its titles/panels
              // (Ali, 26 Dec 2026): dynamic areas stay empty
              // until data lands; only the top loading bar
              // shows while loading, no second loader.
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    PageTitle.spacingAfter,
                    20,
                    28,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: const Color(0x8C2DD4BF),
                          width: 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x3314B8A6),
                            blurRadius: 45,
                            offset: Offset(0, 18),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 42,
                                backgroundColor: const Color(0xFF14B8A6),
                                backgroundImage: avatarUrl == null
                                    ? null
                                    : NetworkImage(avatarUrl),
                                child: avatarUrl == null
                                    ? FaText(
                                        name.isEmpty
                                            ? 'M'
                                            : name[0].toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 34,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 11,
                                          height: 11,
                                          decoration: const BoxDecoration(
                                            color: Color(0xFF14B8A6),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        FaText(
                                          s.signedIn,
                                          style: TextStyle(
                                            color: Color(0xFF0F766E),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    FaText(
                                      name,
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                    FaText(
                                      email,
                                      style: const TextStyle(
                                        color: Color(0xFF52708F),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (!_loading)
                                _badge(
                                  roleLabel,
                                  const Color(0xFF14B8A6),
                                  textColor: Colors.white,
                                ),
                              _badge(
                                s.level(app.selectedLevelTitle),
                                const Color(0xFFE0F2FE),
                              ),
                              if (_memberSince != null)
                                _badge(
                                  s.memberSince(_memberSince!),
                                  const Color(0xFFE0F2FE),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 1.45,
                      children: [
                        _stat(
                          Icons.queue_music,
                          _loading ? '' : '${app.playlists.length}',
                          s.playlists,
                        ),
                        _stat(
                          Icons.style,
                          _loading ? '' : '$playlistWords',
                          s.wordsInPlaylists,
                        ),
                        _stat(
                          Icons.repeat,
                          _loading ? '' : '$_repeatCount',
                          s.repeatSettings,
                        ),
                        _stat(
                          Icons.local_fire_department,
                          _loading ? '' : '$_streak',
                          s.dayStreak,
                        ),
                        _stat(
                          Icons.school,
                          _loading ? '' : '$_practiced',
                          s.practiced,
                        ),
                        _stat(
                          Icons.verified,
                          _loading ? '' : '$_learned',
                          s.learned,
                        ),
                        _stat(
                          Icons.event_available,
                          _loading ? '' : '$_due',
                          s.dueReview,
                        ),
                        _stat(
                          Icons.track_changes,
                          app.selectedLevelTitle,
                          s.currentLevel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Quiz scores over time (Ali, 28 Dec 2026):
                    // every completed quiz, time on the
                    // horizontal axis.
                    _panel(
                      title: s.quizHistory,
                      child: _loading
                          ? const SizedBox(height: 180)
                          : QuizHistoryChart(entries: _quizHistory),
                    ),
                    const SizedBox(height: 24),
                    _panel(
                      title: s.yourLevel,
                      subtitle: s.yourLevelSub,
                      child: HoverSelect(
                        // Active level teal -> sky (Ali, 30 Dec
                        // 2026, web .level-chip--active).
                        triggerColors: const [
                          Color(0xFF0D9488),
                          Color(0xFF38BDF8),
                        ],
                        value: app.selectedLevel,
                        options: [
                          for (final option in app.visibleLevelOptions)
                            HoverSelectOption(
                              value: option.value,
                              label: option.value == 'none'
                                  ? s.noneLevel
                                  : option.title,
                            ),
                        ],
                        onChanged: app.setSelectedLevel,
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Two language settings (Ali, 26 Dec 2026):
                    // 1) text language fa/en, 2) native->learning
                    // pair, only fa-en for now.
                    _panel(
                      title: s.uiLanguageTitle,
                      subtitle: s.uiLanguageSub,
                      child: HoverSelect(
                        value: language.uiLanguage,
                        options: const [
                          HoverSelectOption(value: 'fa', label: 'فارسی'),
                          HoverSelectOption(value: 'en', label: 'English'),
                        ],
                        onChanged: (v) => language.setUiLanguage(v),
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Just the two languages, no explanation
                    // (Ali, 28 Dec 2026). The pair setting itself
                    // stays stored in LanguageService.
                    _panel(
                      title: s.pairTitle,
                      child: Column(
                        children: [
                          _languageRow(s.nativeLanguage, s.persian),
                          const SizedBox(height: 12),
                          _languageRow(s.learningLanguage, s.english),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    _panel(
                      title: s.yourPlaylists,
                      subtitle: app.playlists.isEmpty ? s.noPlaylists : null,
                      child: Column(
                        children: [
                          for (final playlist in app.playlists)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: PlaylistThumb(
                                playlist: playlist,
                                size: 42,
                              ),
                              title: FaText(
                                playlist.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                              ),
                              trailing: FaText(
                                _loading
                                    ? ''
                                    : s.wordsCount(
                                        _playlistCounts[playlist.id] ?? 0,
                                      ),
                                style: const TextStyle(
                                  color: Color(0xFF52708F),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Log out at the very end of the scroll (Ali,
                    // 28 Dec 2026): not fixed, seen after scrolling
                    // to the bottom. Same button and handler.
                    const SizedBox(height: 24),
                    Padding(
                      padding: EdgeInsets.zero,
                      child: SizedBox(
                        height: 54,
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _signingOut ? null : _signOut,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFC2187A),
                            side: const BorderSide(
                              color: Color(0x73EC55A5),
                              width: 2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                          icon: _signingOut
                              ? const SizedBox(
                                  width: 44,
                                  child: LoadingProgressBar(
                                    height: 6,
                                    rounded: true,
                                  ),
                                )
                              : const Icon(Icons.logout),
                          label: FaText(
                            s.logout,
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _languageRow(String label, String value) {
    final s = S.of(context);
    return Row(
      children: [
        Expanded(
          child: FaText(
            label,
            textAlign: s.align,
            style: const TextStyle(
              color: Color(0xFF52708F),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        FaText(
          value,
          style: const TextStyle(
            color: AppColors.navy,
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _badge(String text, Color color, {Color textColor = AppColors.navy}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
        ),
        child: FaText(
          text,
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  Widget _stat(IconData icon, String value, String label) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0x7338BDF8)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: const Color(0xFF14B8A6), size: 28),
        const SizedBox(height: 6),
        FaText(
          value,
          style: const TextStyle(
            fontSize: 29,
            height: 1,
            fontWeight: FontWeight.w900,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 4),
        FaText(
          label,
          style: const TextStyle(
            color: Color(0xFF52708F),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _panel({
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    final s = S.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x7338BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: FaText(
              title,
              // Titles centred on every page (Ali, 26 Dec
              // 2026); the subtitle sentence below stays
              // right-aligned in Persian.
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w900,
                color: AppColors.navy,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: PageTitle.spacingAfter),
            SizedBox(
              width: double.infinity,
              child: FaText(
                subtitle,
                textAlign: s.align,
                style: const TextStyle(color: Color(0xFF52708F)),
              ),
            ),
          ],
          const SizedBox(height: PageTitle.spacingAfter),
          child,
        ],
      ),
    );
  }
}
