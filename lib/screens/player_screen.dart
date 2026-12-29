import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/language_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_notice.dart';
import '../widgets/loading_layer.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/playlist_dropdown.dart';
import '../widgets/playlist_thumb.dart';
import '../widgets/restart_widget.dart';
import '../widgets/slide_routes.dart';
import 'categories_tray.dart';
import 'login_screen.dart';
import 'playlist_tray.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';
import '../widgets/fa_text.dart';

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
      actionLabel: needsLogin ? S.of(context).login : null,
      onAction: needsLogin
          ? () {
              Navigator.of(context).push(slideUpRoute(const LoginScreen()));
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

  void _openQuiz() {
    Navigator.of(context)
        .push(slideFromLeftRoute(QuizScreen(onNavigate: _onNavTap)));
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
          // Play dock (Ali, 30 Dec 2026, web parity): playlist
          // + play + shuffle, every button the SAME square
          // size (56 in the app, 70 on web desktop), inside a
          // rounded-rectangle wrapper with very low opacity
          // seen like a soft shadow. Prev/next are the big
          // half-opacity arrows on the picture sides, exactly
          // double the dock buttons, like the web. Immersive:
          // tapping empty space slides dock + bottom nav away
          // — only picture, phrase and arrows remain; tapping
          // empty space again brings everything back.
          if (!_categoriesOpen && !_playlistOpen)
            ClipRect(
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                heightFactor: _navVisible ? 1 : 0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeInOut,
                  offset: _navVisible ? Offset.zero : const Offset(0, 1),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 450),
                    opacity: _navVisible ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: !_navVisible,
                      child: Container(
                        color: AppColors.titleBg,
                        padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x140B307B),
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x290B307B),
                                blurRadius: 44,
                                offset: Offset(0, 18),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PlaylistDropdownButton(
                                size: 56,
                                menuAbove: true,
                                showChevron: true,
                                onOpenOverview: () =>
                                    setState(() => _playlistOpen = true),
                              ),
                              const SizedBox(width: 16),
                              _SideButton(
                                icon: Icons.play_arrow,
                                size: 56,
                                iconSize: 34,
                                active:
                                    provider.isAutoplay &&
                                    !provider.isUserPaused,
                                activeGradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF86D4F8),
                                    Color(0xFFCFFFEB),
                                  ],
                                ),
                                onTap: provider.togglePlay,
                              ),
                              const SizedBox(width: 16),
                              Tooltip(
                                richMessage: WidgetSpan(
                                  child: FaText(S.of(context).shufflePlay),
                                ),
                                child: _SideButton(
                                  icon: Icons.shuffle,
                                  size: 56,
                                  iconSize: 34,
                                  active: provider.isRandom,
                                  activeGradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFCFFFEB),
                                      Color(0xFF86D4F8),
                                    ],
                                  ),
                                  onTap: provider.toggleRandom,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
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
          // Immersive/nav hidden: reserve the system bottom
          // inset so nothing drops under the Android bar.
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
            height: _navVisible ? 0 : MediaQuery.of(context).viewPadding.bottom,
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
                  left: 16,
                  right: 16,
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
                      child: FaText(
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
                        FaText(
                          provider.selectedPlaylist != null
                              ? S
                                    .of(context)
                                    .playlistIsEmpty(
                                      provider.selectedPlaylist!.title,
                                    )
                              : S.of(context).noPlaylistSelected,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.titleText,
                            // Web .empty-playlist-text is 26px.
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FaText(
                          S.of(context).addPhrasesFromPanel,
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
              // Prev/next arrows (Ali, 30 Dec 2026, web
              // parity): exactly double the 56 dock buttons
              // (112 square, radius 24), half opacity; on
              // press/hover only the background tints sky and
              // opacity rises — the icon colour never changes.
              // They stay in immersive mode with the picture
              // and phrase.
              if (!_categoriesOpen && !_playlistOpen) ...[
                Positioned(
                  left: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _ArrowButton(
                      icon: Icons.chevron_left,
                      onTap: () => provider.goToPrevious(playMain: true),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _ArrowButton(
                      icon: Icons.chevron_right,
                      onTap: () => provider.goToNext(playMain: true),
                    ),
                  ),
                ),
              ],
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
  final bool active;
  final double size;
  final double iconSize;
  final Gradient? activeGradient;

  const _SideButton({
    required this.icon,
    required this.onTap,
    this.active = false,
    this.size = 56,
    this.iconSize = 34,
    this.activeGradient,
  });

  @override
  Widget build(BuildContext context) {
    // Active play/shuffle (Ali, 30 Dec 2026, web parity):
    // soft sky-mint gradient (play sky->mint, shuffle
    // mint->sky), navy icon, NO border and NO ring.
    // Inactive keeps the web side-button look: #42424238
    // background, grey #989898 icon, square radius 12.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: active ? activeGradient : null,
        color: active ? null : AppColors.sideBtn,
        borderRadius: BorderRadius.circular(12),
        boxShadow: active
            ? const [
                BoxShadow(
                  color: Color(0x7386D4F8),
                  blurRadius: 22,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Icon(
            icon,
            color: active ? const Color(0xFF123A63) : AppColors.grayIcon,
            size: iconSize,
          ),
        ),
      ),
    );
  }
}

/// Big prev/next arrow (Ali, 30 Dec 2026): 112 square (double
/// the dock buttons), radius 24, half opacity; pressed/hover
/// raises opacity and tints only the background sky — the
/// #1173c6 icon colour stays exactly as-is.
class _ArrowButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _ArrowButton({required this.icon, required this.onTap});

  @override
  State<_ArrowButton> createState() => _ArrowButtonState();
}

class _ArrowButtonState extends State<_ArrowButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _pressed = true),
      onExit: (_) => setState(() => _pressed = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _pressed ? 0.75 : 0.5,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              color: _pressed
                  ? const Color(0x7386D4F8)
                  : Colors.white.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(24),
              boxShadow: _pressed
                  ? const [
                      BoxShadow(
                        color: Color(0x471173C6),
                        blurRadius: 34,
                        offset: Offset(0, 14),
                      ),
                    ]
                  : null,
            ),
            child: Icon(widget.icon, size: 80, color: const Color(0xFF1173C6)),
          ),
        ),
      ),
    );
  }
}
