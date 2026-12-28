import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_logo.dart';
import '../widgets/app_notice.dart';
import '../widgets/loading_layer.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/playlist_dropdown.dart';
import '../widgets/playlist_thumb.dart';
import '../widgets/restart_widget.dart';
import '../widgets/slide_routes.dart';
import 'categories_tray.dart';
import 'landing_screen.dart';
import 'login_screen.dart';
import 'playlist_tray.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    this.openCategories = false,
    this.openPlaylists = false,
  });
  final bool openCategories;
  final bool openPlaylists;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late bool _categoriesOpen = widget.openCategories;
  late bool _playlistOpen = widget.openPlaylists;
  // Bottom nav floats away on empty-space tap (Ali, 25 Dec 2026).
  bool _navVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppProvider>().addListener(_onNotice);
    });
  }

  // Action toast (Ali, 18 Dec 2026, item 5): short message, the
  // playlist's picture small inside it when the action is about a
  // playlist, and NO progress bar.
  void _onNotice() {
    final provider = context.read<AppProvider>();
    final message = provider.notice;
    if (message == null || !mounted) return;
    final playlist = provider.noticePlaylist;
    final needsLogin = provider.noticeNeedsLogin;
    provider.clearNotice();
    // Themed notification (Ali, 21 Dec 2026): teal/green-blue
    // with the #86d4f8 sky, matching the web; no progress bar.
    // Guest login prompt stays longer so the button is tappable;
    // ordinary notices keep 3 seconds.
    showAppNotice(
      context,
      message: message,
      leading: playlist != null
          ? PlaylistThumb(playlist: playlist, size: 36)
          : null,
      duration: Duration(seconds: needsLogin ? 6 : 3),
      actionLabel: needsLogin ? 'ورود' : null,
      onAction: needsLogin
          ? () {
              Navigator.of(context)
                  .push(slideUpRoute(const LoginScreen()));
            }
          : null,
    );
  }

  // Bottom-nav destinations (Ali, 24 Dec 2026): the same openers
  // that used to live in the top corners / controls dropdown,
  // relocated into the thumb-zone bar. No new behaviour.
  void _onNavTap(int index) {
    switch (index) {
      case 0:
        setState(() {
          _categoriesOpen = false;
          _playlistOpen = false;
        });
      case 1:
        setState(() {
          _categoriesOpen = true;
          _playlistOpen = false;
        });
      case 2:
        setState(() => _playlistOpen = true);
      case 3:
        _openQuiz();
      case 4:
        _openAccount();
    }
  }

  // Small logo tap goes to the home page (Ali, 28 Dec
  // 2026), the same destination the old home-logo button
  // had.
  void _goHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LandingScreen()),
      (_) => false,
    );
  }

  void _openQuiz() {
    Navigator.of(context).push(slideFromLeftRoute(QuizScreen(onNavigate: _onNavTap)));
  }

  void _openAccount() {
    // Profile goes straight to the profile page (Ali, 25 Dec
    // 2026): no account sheet, no logout option here — logout
    // lives inside the profile page itself.
    final auth = context.read<AuthProvider>();
    Navigator.of(context).push(
      auth.isLoggedIn
          ? MaterialPageRoute(
              builder: (_) => ProfileScreen(onNavigate: _onNavTap),
            )
          : slideUpRoute(const LoginScreen()),
    );
  }

  @override
  void dispose() {
    try {
      context.read<AppProvider>().removeListener(_onNotice);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final auth = context.watch<AuthProvider>();
    final phrase = provider.currentPhrase;
    final imageUrl = phrase?.picture != null && phrase!.picture!.isNotEmpty
        ? SupabaseService.getPublicUrl(phrase.picture)
        : null;

    return Scaffold(
      backgroundColor: AppColors.titleBg,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Sticky player bar directly above the bottom nav
          // (Ali, 24 Dec 2026): prev / random / the same one
          // play-pause button (centred) / next, relocated.
          // Bar +5dp taller with widths scaled in proportion
          // (Ali, 25 Dec 2026): 72->77, side 48->51, play 56->60.
          // Bar height doubled, play/prev/next ~15% wider
          // (Ali, 27 Dec 2026): 77->154, prev/next 51->59,
          // play 60->69; shuffle/dropdown unchanged.
          // Prev/next another 20% bigger (Ali, 28 Dec 2026):
          // 59->71, icon 35->42; play/shuffle/dropdown
          // unchanged. Side padding/gap shrink on narrow
          // phones so the groups never overlap play. Page
          // background = bar background (titleBg) everywhere,
          // including under the picture.
          // from the top-left stack, the controls dropdown and
          // the bottom-corner arrows. Shown on the phrase
          // display; the trays get the full height above the nav.
          if (!_categoriesOpen && !_playlistOpen)
            // When the app toolbar slides away, its bottom
            // safe-area inset collapses with it, which used
            // to drop this player bar UNDER the Android
            // system navigation bar (Ali, 26 Dec 2026). The
            // toolbar leaves the frame, but the player bar
            // stops at the system bar: it grows by exactly
            // the system bottom inset (animated with the
            // toolbar) and keeps its controls in the top
            // 154dp, fully visible and tappable above the
            // system bar. Toolbar back = inset back to 0,
            // player bar above the toolbar again.
            AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              height: 154 +
                  (_navVisible
                      ? 0
                      : MediaQuery.of(context).viewPadding.bottom),
              padding: EdgeInsets.only(
                bottom: _navVisible
                    ? 0
                    : MediaQuery.of(context).viewPadding.bottom,
              ),
              color: AppColors.titleBg,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Fixed widths: prev/next 71 + shuffle/dropdown
                  // 51 each side + play 69 = 313. Whatever width
                  // is left becomes side padding + gap (normally
                  // 8 + 6), shrinking on narrow phones instead
                  // of overlapping the centred play button.
                  final avail = ((constraints.maxWidth - 313) / 2).clamp(
                    2.0,
                    14.0,
                  );
                  final gap = avail / 2 > 6 ? 6.0 : avail / 2;
                  final sidePad = avail - gap;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: sidePad),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SideButton(
                                icon: Icons.chevron_left,
                                size: 71,
                                iconSize: 42,
                                blueTint: true,
                                onTap: () =>
                                    provider.goToPrevious(playMain: true),
                              ),
                              SizedBox(width: gap),
                              _SideButton(
                                icon: Icons.shuffle,
                                playing: provider.isRandom,
                                onTap: provider.toggleRandom,
                              ),
                            ],
                          ),
                        ),
                      ),
                      _SideButton(
                        icon: Icons.play_arrow,
                        size: 69,
                        iconSize: 35,
                        playing: provider.isAutoplay && !provider.isUserPaused,
                        onTap: provider.togglePlay,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.only(right: sidePad),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Playlist dropdown on the player bar
                              // (Ali, 25 Dec 2026): switch the active
                              // playlist right here, same 51dp square
                              // + chevron as web mobile; menu opens
                              // upward, overview item opens the tray.
                              PlaylistDropdownButton(
                                size: 51,
                                menuAbove: true,
                                showChevron: true,
                                onOpenOverview: () =>
                                    setState(() => _playlistOpen = true),
                              ),
                              SizedBox(width: gap),
                              _SideButton(
                                icon: Icons.chevron_right,
                                size: 71,
                                iconSize: 42,
                                blueTint: true,
                                onTap: () => provider.goToNext(playMain: true),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          CollapsibleMobileBottomNav(
            visible: _navVisible,
            child: MobileBottomNav(
              activeIndex: _playlistOpen ? 2 : (_categoriesOpen ? 1 : 0),
              isLoggedIn: auth.isLoggedIn,
              onTap: _onNavTap,
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        left: false,
        right: false,
        bottom: true,
        // Gestures (Ali, 25 Dec 2026): tap empty space toggles
        // the bottom nav (controls/cards/scrolls win the arena,
        // so only truly empty taps land here); on the home
        // phrase display swipe left = next word, swipe right =
        // previous, swipe down = restart the app from scratch.
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _navVisible = !_navVisible),
          onHorizontalDragEnd: (details) {
            if (_categoriesOpen || _playlistOpen) return;
            final velocity = details.primaryVelocity ?? 0;
            if (velocity < -250) {
              provider.goToNext(playMain: true);
            } else if (velocity > 250) {
              provider.goToPrevious(playMain: true);
            }
          },
          onVerticalDragEnd: (details) {
            if (_categoriesOpen || _playlistOpen) return;
            if ((details.primaryVelocity ?? 0) > 350) {
              RestartWidget.restartApp(context);
            }
          },
          child: Stack(
          children: [
            Positioned.fill(
              child: imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      placeholder: (_, _) =>
                          const ColoredBox(color: AppColors.titleBg),
                      errorWidget: (_, _, _) =>
                          const ColoredBox(color: AppColors.titleBg),
                    )
                  : const ColoredBox(color: AppColors.titleBg),
            ),
            if (phrase != null && !_playlistOpen)
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                // Clear of the small logo in the top-left
                // corner (Ali, 28 Dec 2026); symmetric so
                // the phrase stays centred.
                left: 60,
                right: 60,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.titleBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      phrase.phrase,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontSize: 45,
                        fontWeight: FontWeight.bold,
                        height: 1.1,
                        shadows: [
                          Shadow(
                            offset: Offset(5, 3),
                            blurRadius: 8,
                            color: Color(0xFF192023),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Small logo on every page (Ali, 28 Dec 2026):
            // top-left corner; the trays slide over it and
            // carry their own. Tap goes home.
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 12,
              child: AppLogo(onTap: _goHome),
            ),
            if (phrase == null && !provider.isLoading && !_playlistOpen)
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 24,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x8C111B1F),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.queue_music,
                        color: AppColors.titleText,
                        size: 48,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        provider.selectedPlaylist != null
                            ? '"${provider.selectedPlaylist!.title}" is empty'
                            : 'No playlist selected',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.titleText,
                          // Web .empty-playlist-text is 26px.
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Add phrases to it from the playlist panel',
                        // Web .empty-playlist-hint is 15px.
                        style: TextStyle(
                          color: AppColors.titleText,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              top: _categoriesOpen ? 0 : -MediaQuery.of(context).size.height,
              left: 0,
              right: 0,
              bottom: _categoriesOpen ? 0 : null,
              height: _categoriesOpen
                  ? null
                  : MediaQuery.of(context).size.height,
              child: CategoriesTray(
                onClose: () => setState(() => _categoriesOpen = false),
                onGoHome: _goHome,
              ),
            ),
            // Item 4: the overall playlist tray slides in from the
            // RIGHT; its back button slides it out again.
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              top: 0,
              bottom: 0,
              left: _playlistOpen ? 0 : MediaQuery.of(context).size.width,
              width: MediaQuery.of(context).size.width,
              child: PlaylistTray(
                onClose: () => setState(() => _playlistOpen = false),
                onGoHome: _goHome,
                // Empty playlist -> عبارات page (Ali, 27 Dec 2026).
                onGoToPhrases: () => setState(() {
                  _playlistOpen = false;
                  _categoriesOpen = true;
                }),
              ),
            ),
            if (provider.isLoading) ...[
              const Positioned.fill(child: LoadingLayer()),
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LoadingProgressBar(),
              ),
            ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SideButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool playing;
  final double size;
  final double iconSize;

  /// Prev/next (Ali, 25 Dec 2026): a little of the app theme
  /// blue, keeping the same low opacity as before.
  final bool blueTint;

  const _SideButton({
    required this.icon,
    required this.onTap,
    this.playing = false,
    this.size = 51,
    this.iconSize = 30,
    this.blueTint = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: playing
          ? AppColors.playGreenBg
          : blueTint
          ? AppColors.secondary.withValues(alpha: 0.22)
          : AppColors.sideBtn,
      // Square buttons, per Ali — no rounded-xl here.
      borderRadius: BorderRadius.circular(4),
      elevation: 8,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            color: playing
                ? AppColors.playGreenIcon
                : blueTint
                ? AppColors.secondary.withValues(alpha: 0.9)
                : AppColors.grayIcon,
            size: iconSize,
          ),
        ),
      ),
    );
  }
}
