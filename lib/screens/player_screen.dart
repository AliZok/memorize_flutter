import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_notice.dart';
import '../widgets/loading_layer.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/playlist_thumb.dart';
import 'categories_tray.dart';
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
                  .push(MaterialPageRoute(builder: (_) => const LoginScreen()));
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
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => QuizScreen(onNavigate: _onNavTap),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  void _openAccount() {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.primary,
      builder: (ctx) {
        var signingOut = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    auth.user?.email ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: signingOut
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ProfileScreen(onNavigate: _onNavTap),
                                ),
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.loadingStart,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: const Text('My profile'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: signingOut
                          ? null
                          : () async {
                              setSheetState(() => signingOut = true);
                              try {
                                await WidgetsBinding.instance.endOfFrame;
                                await auth.signOut();
                                if (ctx.mounted) Navigator.pop(ctx);
                              } catch (_) {
                                setSheetState(() => signingOut = false);
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.navy,
                        side: const BorderSide(color: AppColors.navy),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: signingOut
                          ? const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: LoadingProgressBar(
                                height: 6,
                                rounded: true,
                              ),
                            )
                          : const Text('خروج'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
      backgroundColor: AppColors.stageBg,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Sticky player bar directly above the bottom nav
          // (Ali, 24 Dec 2026): prev / random / the same one
          // play-pause button (56dp, centred) / next, relocated
          // from the top-left stack, the controls dropdown and
          // the bottom-corner arrows. Shown on the phrase
          // display; the trays get the full height above the nav.
          if (!_categoriesOpen && !_playlistOpen)
            Container(
              height: 72,
              color: AppColors.titleBg,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SideButton(
                            icon: Icons.chevron_left,
                            onTap: () => provider.goToPrevious(playMain: true),
                          ),
                          const SizedBox(width: 8),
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
                    size: 56,
                    playing: provider.isAutoplay && !provider.isUserPaused,
                    onTap: provider.togglePlay,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _SideButton(
                        icon: Icons.chevron_right,
                        onTap: () => provider.goToNext(playMain: true),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          MobileBottomNav(
            activeIndex: _playlistOpen ? 2 : (_categoriesOpen ? 1 : 0),
            isLoggedIn: auth.isLoggedIn,
            onTap: _onNavTap,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        left: false,
        right: false,
        bottom: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      placeholder: (_, _) =>
                          const ColoredBox(color: AppColors.stageBg),
                      errorWidget: (_, _, _) =>
                          const ColoredBox(color: AppColors.stageBg),
                    )
                  : const ColoredBox(color: AppColors.stageBg),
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
    );
  }
}

class _SideButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool playing;
  final double size;

  const _SideButton({
    required this.icon,
    required this.onTap,
    this.playing = false,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: playing ? AppColors.playGreenBg : AppColors.sideBtn,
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
            color: playing ? AppColors.playGreenIcon : AppColors.grayIcon,
            size: 28,
          ),
        ),
      ),
    );
  }
}
