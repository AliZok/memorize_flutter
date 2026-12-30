import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../models/phrase.dart';
import '../models/playlist.dart';
import '../providers/app_provider.dart';
import '../services/language_service.dart';
import '../services/meanings_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import 'fa_text.dart';
import 'playlist_thumb.dart';

// Learner-facing phrase card, mirroring the web PhraseCard as a
// client sees it: title, picture, the play / Persian voice
// buttons and the two repeat inputs (First repeat = English
// loop, Loop = total loop). Ali, 16 Dec 2026: the repeat inputs
// the boss sees on the web are visible to every learner; a
// logged-in user edits them for themselves only (saved per
// user, never to the phrases table), logged out they show the
// phrase defaults disabled. Level/type/category live on the
// flip back. Tapping the word itself flips the card (Ali,
// 18 Dec 2026); the Persian second-voice
// button is always visible when the phrase has one. Content
// editing (rename / type / category / repeat / delete) is admin
// work and stays web-only. Each voice has ONE button only: while
// a tapped voice loads it shows a spinner until playback starts,
// then the same button shows pause while playing and play again
// when paused/ended (never play and pause side by side).
//
// Tapping the word itself, or the card's non-clickable empty
// area, flips it (3D rotationY) to a detail back: phrase,
// Persian meaning, level, category and type; tapping again
// flips it back. The other clickable parts (play, Persian
// voice, seek slider, playlist check, repeat inputs) keep
// their own gestures and never flip the card: the flip
// detector sits behind the content and only receives taps
// that fall through the non-clickable areas, which are
// wrapped in IgnorePointer.
class PhraseCard extends StatefulWidget {
  final Phrase phrase;
  final int index;
  // Playlist-page mode (Ali, 28 Dec 2026): when [playlist] is
  // set, the card differs from the category card — the repeat
  // counts are visible from the start and a «حذف از پلی‌لیست»
  // button sits at the very bottom, removing the word from
  // this playlist only.
  final Playlist? playlist;

  const PhraseCard({
    super.key,
    required this.phrase,
    required this.index,
    this.playlist,
  });

  @override
  State<PhraseCard> createState() => _PhraseCardState();
}

class _PhraseCardState extends State<PhraseCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _flipped = false;
  // Ali, 26 Dec 2026: repeats stay hidden until the phrase is
  // sent to a playlist from this card.
  bool _repeatsOpen = false;
  bool _addingToPlaylist = false;
  bool _removingFromPlaylist = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    // Parse the meanings asset once, ahead of the first flip.
    MeaningsService.instance.load();
  }

  @override
  void didUpdateWidget(PhraseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Grid cells are recycled by position: a new phrase in this
    // cell must start on its front, not inherit the flip.
    if (oldWidget.phrase.id != widget.phrase.id) {
      _flipped = false;
      _repeatsOpen = false;
      _addingToPlaylist = false;
      _removingFromPlaylist = false;
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    setState(() => _flipped = !_flipped);
    if (_flipped) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final phrase = widget.phrase;
    final imageUrl = phrase.picture != null && phrase.picture!.isNotEmpty
        ? SupabaseService.getPublicUrl(phrase.picture)
        : null;
    String categoryTitle = 'None';
    if (phrase.categoryId != null) {
      categoryTitle = 'Unknown';
      for (final c in provider.categories) {
        if (c.id == phrase.categoryId) {
          categoryTitle = c.title;
          break;
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.all(4),
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final t = _animation.value;
          final showBack = t >= 0.5;
          // Front rotates 0 -> pi/2; the back continues pi/2 -> pi
          // but is pre-rotated by -pi so it lands upright (never
          // mirrored) at t = 1.
          final angle = showBack ? (t - 1) * math.pi : t * math.pi;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: showBack
                ? _buildBack(provider, categoryTitle)
                : _buildFront(provider, imageUrl),
          );
        },
      ),
    );
  }

  Widget _buildFront(AppProvider provider, String? imageUrl) {
    final phrase = widget.phrase;
    return Stack(
      children: [
        // Flip surface behind everything: only taps on the
        // non-clickable empty area reach it.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleFlip,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.cardTint,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        Padding(
          // Web .my-cart has .some-padding (4px on mobile).
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Side padding keeps the title clear of the playlist
              // check (top-right) so the two taps never overlap.
              Padding(
                // Ali, 26 Dec 2026: 5px padding above and below
                // the word title.
                padding: const EdgeInsets.fromLTRB(20, 5, 20, 5),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Ali, 18 Dec 2026: tapping the word itself
                  // shows its own card, flip-animated (toggle).
                  // Playback stays on the one play button.
                  onTap: _toggleFlip,
                  child: FaText(
                    phrase.phrase,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.navy,
                      // Ali, 26 Dec 2026: word title another
                      // 20% bigger (16.8 -> 20.16).
                      fontSize: 20.16,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
              // Web .player-wrap has mb-2 (8px) below the title.
              const SizedBox(height: 8),
              // The picture fills the rest of the compact card:
              // no fixed height, no dead space under it, and the
              // flip back keeps the exact same card size.
              Expanded(
                child: _MiniPlayer(
                  phrase: phrase,
                  imageUrl: imageUrl,
                  hasVoice: phrase.voice != null && phrase.voice!.isNotEmpty,
                  hasSecond:
                      phrase.voiceSecond != null &&
                      phrase.voiceSecond!.isNotEmpty,
                  onPlay: () => provider.toggleEnglishVoice(phrase),
                  onToggleSecond: () => provider.toggleSecondVoice(phrase),
                ),
              ),
              const SizedBox(height: 6),
              // Ali, 26 Dec 2026: below the picture, a
              // «برو به پلی‌لیست» button; playlists open like a
              // select box, and after picking one the two
              // repeat inputs slide out from under the card.
              // On the playlists page there is no such button:
              // «حذف از پلی‌لیست» is the last element of the
              // card, below the repeat counts (Ali, 28 Dec
              // 2026).
              if (widget.playlist == null) _goToPlaylistButton(provider),
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                // In a playlist the repeat counts are visible
                // from the start (Ali, 28 Dec 2026); on the
                // category card they slide out after picking a
                // playlist, as before.
                child: (_repeatsOpen || widget.playlist != null)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _RepeatInputs(phrase: phrase),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              if (widget.playlist != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _removeFromPlaylistButton(provider),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _goToPlaylistButton(AppProvider provider) {
    final s = S.of(context);
    // Already in one of the user's own playlists (Ali, 30 Dec
    // 2026): the button takes the theme active colour
    // (checkOn, the checked category colour), no border.
    // Guests / default-only membership never colour it.
    final inPlaylist = provider.phraseInOwnPlaylist(widget.phrase.id);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _addingToPlaylist ? () {} : () => _pickPlaylist(provider),
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: inPlaylist ? AppColors.checkOn : AppColors.secondary,
          borderRadius: BorderRadius.circular(7),
          boxShadow: inPlaylist
              ? const [
                  BoxShadow(
                    color: Color(0x6682F2FF),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_addingToPlaylist)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.navy,
                ),
              )
            else
              const Icon(
                Icons.subdirectory_arrow_right,
                size: 18,
                color: AppColors.navy,
              ),
            const SizedBox(width: 6),
            Flexible(
              child: FaText(
                s.goToPlaylist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // «حذف از پلی‌لیست» at the very bottom of the playlist
  // card (Ali, 28 Dec 2026): a playlist-remove symbol plus
  // the label, so it reads as leaving this playlist only —
  // not a trash can deleting the word from everywhere.
  Widget _removeFromPlaylistButton(AppProvider provider) {
    final s = S.of(context);
    const accent = Color(0xFFC62828);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _removingFromPlaylist
          ? () {}
          : () => _removeFromPlaylist(provider),
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1F1),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_removingFromPlaylist)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: accent),
              )
            else
              const Icon(Icons.playlist_remove, size: 20, color: accent),
            const SizedBox(width: 6),
            Flexible(
              child: FaText(
                s.removeFromPlaylist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeFromPlaylist(AppProvider provider) async {
    final playlist = widget.playlist;
    if (playlist == null) return;
    if (!provider.isLoggedIn) {
      provider.showLoginNotice();
      return;
    }
    // Loading first: the spinner paints on the delete button,
    // then the removal runs; the card leaves the list only
    // after it succeeds (provider updates + notifies).
    setState(() => _removingFromPlaylist = true);
    await WidgetsBinding.instance.endOfFrame;
    await provider.removePhraseFromPlaylist(widget.phrase, playlist);
    if (!mounted) return;
    setState(() => _removingFromPlaylist = false);
  }

  Future<void> _pickPlaylist(AppProvider provider) async {
    final s = S.of(context);
    if (!provider.isLoggedIn) {
      provider.showLoginNotice();
      return;
    }
    final playlists = provider.playlists;
    // Playlists already containing this word colour active in
    // the open menu (Ali, 30 Dec 2026), own playlists only.
    final containing = provider.ownPlaylistIdsContainingPhrase(
      widget.phrase.id,
    );
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: FaText(
                s.playlists,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (playlists.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: FaText(
                  s.noPlaylistsYet,
                  textAlign: s.align,
                  style: const TextStyle(color: AppColors.navy),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: playlists.length,
                  // Covers in the word playlist dropdown (Ali,
                  // 30 Dec 2026, web parity): each playlist
                  // shows its own cover picture, like the
                  // category dropdown and the web word card.
                  itemBuilder: (_, i) {
                    final inThis = containing.contains(playlists[i].id);
                    return ListTile(
                      // Containing playlist: active-colour wash,
                      // bold navy title and a check, no border.
                      tileColor: inThis
                          ? AppColors.checkOn.withValues(alpha: 0.45)
                          : null,
                      leading: PlaylistThumb(playlist: playlists[i], size: 36),
                      title: FaText(
                        playlists[i].title,
                        style: TextStyle(
                          color: AppColors.navy,
                          fontWeight: inThis
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      trailing: inThis
                          ? const Icon(
                              Icons.check_circle,
                              size: 20,
                              color: AppColors.noticeTeal,
                            )
                          : null,
                      onTap: () =>
                          Navigator.of(sheetContext).pop(playlists[i].id),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    // Loading first, then the add; repeats slide out after.
    setState(() => _addingToPlaylist = true);
    await provider.addPhrasesToPlaylist([widget.phrase.id], picked);
    if (!mounted) return;
    setState(() {
      _addingToPlaylist = false;
      _repeatsOpen = true;
    });
  }

  Widget _buildBack(AppProvider provider, String categoryTitle) {
    final phrase = widget.phrase;
    final level = phrase.normalizedLevel;
    final hasCategory = categoryTitle != 'None' && categoryTitle != 'Unknown';
    // The whole back is non-clickable: any tap flips back.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleFlip,
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, AppColors.secondary],
          ),
          border: Border.all(color: AppColors.arrow),
          borderRadius: BorderRadius.circular(8),
        ),
        child: IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _Badge(
                      text: level == 'none' ? S.of(context).noneLevel : level,
                      background: AppColors.text2,
                      foreground: AppColors.primary,
                    ),
                    _Badge(
                      text: phrase.mainCategoryId == 2
                          ? S.of(context).sentence
                          : S.of(context).phrase,
                      background: AppColors.arrow,
                      foreground: AppColors.navy,
                    ),
                  ],
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: FaText(
                          phrase.phrase,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: ValueListenableBuilder<bool>(
                          valueListenable:
                              MeaningsService.instance.loadedNotifier,
                          builder: (context, loaded, _) {
                            final meaning = MeaningsService.instance.meaningFor(
                              phrase.phrase,
                            );
                            final text =
                                meaning ??
                                (loaded
                                    ? S.of(context).meaningNotRegistered
                                    : S.of(context).loadingMeaning);
                            return FaText(
                              text,
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.rtl,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.text2,
                                fontSize: meaning != null ? 20 : 14,
                                fontWeight: FontWeight.w700,
                                height: 1.35,
                              ),
                            );
                          },
                        ),
                      ),
                      if (hasCategory) ...[
                        const SizedBox(height: 10),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x8CFFFFFF),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.category_outlined,
                                  size: 14,
                                  color: AppColors.text2,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: FaText(
                                    categoryTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.text2,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      FaText(
                        S
                            .of(context)
                            .repeatSummary(
                              provider.effectiveMainLoop(phrase),
                              provider.effectiveTotalLoop(phrase),
                            ),
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatefulWidget {
  final Phrase phrase;
  final String? imageUrl;
  final bool hasVoice;
  final bool hasSecond;
  final VoidCallback onPlay;
  final VoidCallback onToggleSecond;

  const _MiniPlayer({
    required this.phrase,
    required this.imageUrl,
    required this.hasVoice,
    required this.hasSecond,
    required this.onPlay,
    required this.onToggleSecond,
  });

  @override
  State<_MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<_MiniPlayer> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final phrase = widget.phrase;
    final secondPlaying = provider.isSecondVoicePlayingFor(phrase);
    final englishPlaying = provider.isEnglishVoicePlayingFor(phrase);
    final englishLoading = provider.isManualVoiceLoadingFor(
      phrase,
      isSecond: false,
    );
    final secondLoading = provider.isManualVoiceLoadingFor(
      phrase,
      isSecond: true,
    );
    final isCurrent = provider.manualPhraseId == phrase.id;

    return Stack(
      fit: StackFit.expand,
      children: [
        // The picture itself is empty area: taps on it fall
        // through to the card's flip surface behind.
        IgnorePointer(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: widget.imageUrl != null
                ? CachedNetworkImage(
                    imageUrl: widget.imageUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) =>
                        Container(color: AppColors.stageBg),
                  )
                : Container(color: const Color(0xFF2A3A42)),
          ),
        ),
        if (widget.hasVoice)
          Center(
            child: GestureDetector(
              onTap: widget.onPlay,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0x6917171B),
                  borderRadius: BorderRadius.circular(7),
                ),
                // Same single 64px square in every state: spinner
                // while this card's English voice loads, pause
                // icon while it is playing (tap pauses), play
                // icon otherwise (idle/paused/ended/error).
                child: englishLoading
                    ? const Center(
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(
                            strokeWidth: 4,
                            color: AppColors.arrow,
                          ),
                        ),
                      )
                    : Icon(
                        englishPlaying ? Icons.pause : Icons.play_arrow,
                        // Web play icon is 60px inside the 64px circle;
                        // amber (#ffc107) pause, like the Persian one.
                        color: englishPlaying
                            ? const Color(0xFFFFC107)
                            : const Color(0xFFACEDEd),
                        size: 60,
                      ),
              ),
            ),
          ),
        if (widget.hasSecond)
          Positioned(
            left: 6,
            bottom: 18,
            child: GestureDetector(
              onTap: widget.onToggleSecond,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0x6917171B),
                  borderRadius: BorderRadius.circular(7),
                ),
                // Same 34px square: spinner while this card's
                // Persian voice loads; web amber (#ffc107) pause
                // icon while it is playing, play icon otherwise.
                child: secondLoading
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.arrow,
                          ),
                        ),
                      )
                    : Icon(
                        secondPlaying ? Icons.pause : Icons.play_arrow,
                        color: secondPlaying
                            ? const Color(0xFFFFC107)
                            : const Color(0xFFACEDEd),
                        size: 22,
                      ),
              ),
            ),
          ),
        // Seek slider, like the web Player.vue timeline under the
        // image: shows the shared player's position for this phrase's
        // voice; dragging seeks (and starts the voice when needed).
        if (widget.hasVoice)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 24,
            child: StreamBuilder<Duration>(
              stream: provider.positionStream,
              builder: (context, posSnap) {
                return StreamBuilder<Duration?>(
                  stream: provider.durationStream,
                  builder: (context, durSnap) {
                    final duration = isCurrent
                        ? (durSnap.data ?? Duration.zero)
                        : Duration.zero;
                    final position = isCurrent
                        ? (posSnap.data ?? Duration.zero)
                        : Duration.zero;
                    final maxMs = duration.inMilliseconds.toDouble();
                    final value =
                        _dragValue ??
                        (maxMs > 0
                            ? position.inMilliseconds.toDouble().clamp(0, maxMs)
                            : 0.0);
                    return SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        activeTrackColor: const Color(0xFF6AADFF),
                        inactiveTrackColor: Colors.white.withValues(
                          alpha: 0.45,
                        ),
                        thumbColor: const Color(0xFF6AADFF),
                      ),
                      // The empty onTap absorbs taps on the slider
                      // strip so they seek instead of flipping.
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: Slider(
                          value: value,
                          max: maxMs > 0 ? maxMs : 1,
                          onChanged: (v) => setState(() => _dragValue = v),
                          onChangeEnd: (v) {
                            setState(() => _dragValue = null);
                            provider.seekManual(
                              phrase,
                              Duration(milliseconds: v.round()),
                              isSecond:
                                  provider.manualIsSecond &&
                                  provider.manualPhraseId == phrase.id,
                            );
                          },
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

// The two repeat inputs from the web card (First repeat /
// Loop), stacked like the web .repeat-elements rows. Visible
// to everyone; editable only when logged in, and then they
// save the user's OWN values (provider.setUserPhraseRepeat).
// Logged out they are disabled and show the phrase defaults.
// The opaque empty onTap absorbs taps on the rows (including
// on the disabled inputs) so they never flip the card, while
// the steppers/field inside keep their own gestures.
class _RepeatInputs extends StatelessWidget {
  final Phrase phrase;

  const _RepeatInputs({required this.phrase});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = S.of(context);
    final enabled = provider.isLoggedIn;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Guest tapping the locked repeat inputs gets the login
      // notice with a Login button; logged in, taps are absorbed
      // here so they never flip the card.
      onTap: enabled ? () {} : provider.showLoginNotice,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Column(
          children: [
            _RepeatStepperRow(
              phraseId: phrase.id,
              label: s.meaningRepeat,
              isLoop: false,
              value: provider.effectiveMainLoop(phrase),
              enabled: enabled,
              saving: provider.isRepeatSavePending(phrase.id, isLoop: false),
              background: AppColors.primary.withValues(alpha: 0.65),
              onChanged: (v) =>
                  provider.setUserPhraseRepeat(phrase, mainLoop: v),
            ),
            const SizedBox(height: 4),
            _RepeatStepperRow(
              phraseId: phrase.id,
              label: s.loopRepeat,
              isLoop: true,
              value: provider.effectiveTotalLoop(phrase),
              enabled: enabled,
              saving: provider.isRepeatSavePending(phrase.id, isLoop: true),
              background: AppColors.secondary.withValues(alpha: 0.45),
              onChanged: (v) =>
                  provider.setUserPhraseRepeat(phrase, totalLoop: v),
            ),
          ],
        ),
      ),
    );
  }
}

class _RepeatStepperRow extends StatefulWidget {
  final int phraseId;
  final String label;
  final bool isLoop;
  final int value;
  final bool enabled;
  // This row's save is in flight: spinner instead of the repeat
  // icon, steppers and field disabled (Ali, 18 Dec 2026).
  final bool saving;
  final Color background;
  final ValueChanged<int> onChanged;

  const _RepeatStepperRow({
    required this.phraseId,
    required this.label,
    required this.isLoop,
    required this.value,
    required this.enabled,
    required this.saving,
    required this.background,
    required this.onChanged,
  });

  @override
  State<_RepeatStepperRow> createState() => _RepeatStepperRowState();
}

class _RepeatStepperRowState extends State<_RepeatStepperRow> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value}');
    _focusNode.addListener(() {
      final focused = _focusNode.hasFocus;
      if (_focused && !focused) _commit();
      _focused = focused;
    });
  }

  @override
  void didUpdateWidget(_RepeatStepperRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Grid cells recycle by position: a new phrase (or a value
    // changed elsewhere) must show its own number, without
    // fighting the user while they are typing in this field.
    if (oldWidget.phraseId != widget.phraseId) {
      _focusNode.unfocus();
      _controller.text = '${widget.value}';
    } else if (!_focused && _controller.text != '${widget.value}') {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_controller.text.trim());
    final clamped = AppProvider.clampRepeatLoop(parsed ?? widget.value);
    _controller.text = '$clamped';
    if (widget.enabled && !widget.saving && clamped != widget.value) {
      widget.onChanged(clamped);
    }
  }

  Widget _stepButton(IconData icon, int delta) {
    final target = widget.value + delta;
    final active =
        widget.enabled &&
        !widget.saving &&
        target >= AppProvider.minRepeatLoop &&
        target <= AppProvider.maxRepeatLoop;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: active ? () => widget.onChanged(target) : null,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: active
              ? AppColors.secondary
              : AppColors.grayIcon.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Icon(
          icon,
          size: 16,
          color: active ? AppColors.navy : AppColors.grayIcon,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: widget.background,
        border: Border.all(color: AppColors.arrow),
        borderRadius: BorderRadius.circular(7),
      ),
      // Ali, 26 Dec 2026: one line title + icon, next line
      // the count selector.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (widget.saving)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.text2,
                  ),
                )
              else
                _RepeatIcon(isLoop: widget.isLoop),
              const SizedBox(width: 4),
              Expanded(
                child: FaText(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _stepButton(Icons.remove, -1),
              const SizedBox(width: 4),
              Expanded(
                child: SizedBox(
                  height: 26,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    enabled: widget.enabled && !widget.saving,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.text2,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                        borderSide: const BorderSide(color: AppColors.arrow),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                        borderSide: const BorderSide(color: AppColors.arrow),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                        borderSide: BorderSide(
                          color: AppColors.grayIcon.withValues(alpha: 0.6),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                        borderSide: const BorderSide(
                          color: AppColors.text2,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onSubmitted: (_) {
                      _commit();
                      _focusNode.unfocus();
                    },
                    onTapOutside: (_) => _focusNode.unfocus(),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _stepButton(Icons.add, 1),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;

  const _Badge({
    required this.text,
    this.background = const Color(0x4DEBFFFC),
    this.foreground = const Color(0xFF047AAE),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: FaText(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// Repeat icons approved by Ali (18 Dec 2026), mirroring the web
// Repeat.vue variants and using the theme colour the old
// Icons.repeat used (AppColors.text2):
// - word repeat: "Aa" with a circular arrow around it.
// - overall loop (design 1): playlist lines with a circular
//   arrow around them.
class _RepeatIcon extends StatelessWidget {
  final bool isLoop;

  const _RepeatIcon({required this.isLoop});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: CustomPaint(painter: _RepeatIconPainter(isLoop: isLoop)),
    );
  }
}

class _RepeatIconPainter extends CustomPainter {
  final bool isLoop;

  const _RepeatIconPainter({required this.isLoop});

  @override
  void paint(Canvas canvas, Size size) {
    // Reference designs use a 100x100 viewBox.
    final scale = size.width / 100;
    canvas.scale(scale);
    final paint = Paint()
      ..color = AppColors.text2
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (isLoop) {
      // Circular arrow: M80 34a32 32 0 1 0 5 20
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(50, 50), radius: 32),
        math.atan2(34 - 50, 80 - 50),
        -(2 * math.pi - 0.6),
        false,
        paint,
      );
      // Arrowhead: M87 18v18H69
      canvas.drawPath(
        Path()
          ..moveTo(87, 18)
          ..lineTo(87, 36)
          ..lineTo(69, 36),
        paint,
      );
      // Playlist lines.
      canvas.drawLine(const Offset(38, 42), const Offset(62, 42), paint);
      canvas.drawLine(const Offset(38, 54), const Offset(62, 54), paint);
      canvas.drawLine(const Offset(38, 66), const Offset(52, 66), paint);
    } else {
      // Circular arrow: M78 38a30 30 0 1 0 4 18
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(50, 50), radius: 30),
        math.atan2(38 - 50, 78 - 50),
        -(2 * math.pi - 0.59),
        false,
        paint,
      );
      // Arrowhead: M84 22v18H66
      canvas.drawPath(
        Path()
          ..moveTo(84, 22)
          ..lineTo(84, 40)
          ..lineTo(66, 40),
        paint,
      );
      final textPainter = TextPainter(
        text: const TextSpan(
          text: 'Aa',
          style: TextStyle(
            color: AppColors.text2,
            fontSize: 30,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(
        canvas,
        Offset(50 - textPainter.width / 2, 50 - textPainter.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_RepeatIconPainter oldDelegate) =>
      oldDelegate.isLoop != isLoop;
}
