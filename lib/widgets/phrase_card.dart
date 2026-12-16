import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../models/phrase.dart';
import '../providers/app_provider.dart';
import '../services/meanings_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';

// Learner-facing phrase card, mirroring the web PhraseCard as a
// client sees it: title tap plays the voice, Persian second-voice
// button always visible when the phrase has one, read-only badges
// and repeat counts. Content editing (rename / type / category /
// repeat / delete) is admin work and stays web-only.
//
// Tapping the card's non-clickable empty area flips it (3D
// rotationY) to a detail back: phrase, Persian meaning, level,
// category and type. The clickable parts (title, play, Persian
// voice, seek slider, playlist check) keep their own gestures and
// never flip the card: the flip detector sits behind the content
// and only receives taps that fall through the non-clickable
// areas, which are wrapped in IgnorePointer.
class PhraseCard extends StatefulWidget {
  final Phrase phrase;
  final int index;

  const PhraseCard({super.key, required this.phrase, required this.index});

  @override
  State<PhraseCard> createState() => _PhraseCardState();
}

class _PhraseCardState extends State<PhraseCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _flipped = false;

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
    final checked = provider.phraseCheckStates[phrase.id] ?? false;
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
                ? _buildBack(categoryTitle)
                : _buildFront(provider, checked, imageUrl, categoryTitle),
          );
        },
      ),
    );
  }

  Widget _buildFront(
    AppProvider provider,
    bool checked,
    String? imageUrl,
    String categoryTitle,
  ) {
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
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => provider.playPhraseVoiceManually(phrase),
                  child: Text(
                    phrase.phrase,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
              // Web .player-wrap has mb-2 (8px) below the title.
              const SizedBox(height: 8),
              _MiniPlayer(
                phrase: phrase,
                imageUrl: imageUrl,
                hasVoice: phrase.voice != null && phrase.voice!.isNotEmpty,
                hasSecond:
                    phrase.voiceSecond != null &&
                    phrase.voiceSecond!.isNotEmpty,
                onPlay: () => provider.playPhraseVoiceManually(phrase),
                onToggleSecond: () => provider.toggleSecondVoice(phrase),
              ),
              // Web .upload-type-switch has 8px margin above the badges.
              const SizedBox(height: 8),
              // Badges + repeat rows shrink to fit short cards
              // (long category titles wrap) instead of overflowing.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Align(
                    alignment: Alignment.topLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            IgnorePointer(
                              child: Wrap(
                                // Web .category-badge sits 8px after the type badge.
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  _Badge(
                                    text: phrase.mainCategoryId == 2
                                        ? 'Sentence'
                                        : 'Phrase',
                                  ),
                                  _Badge(text: categoryTitle),
                                  if (phrase.normalizedLevel != 'none')
                                    _Badge(text: phrase.normalizedLevel),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            IgnorePointer(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _RepeatRow(
                                    label: '',
                                    value: phrase.firstRepeat,
                                  ),
                                  _RepeatRow(
                                    label: 'Loop',
                                    value: phrase.repeat,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => provider.togglePhraseInPlaylist(phrase),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                Icons.check,
                size: 16,
                color: checked ? AppColors.checkOn : const Color(0xFF666666),
              ),
            ),
          ),
        ),
        // Hint that the empty area flips the card.
        const Positioned(
          left: 8,
          bottom: 4,
          child: IgnorePointer(
            child: Icon(Icons.flip, size: 16, color: AppColors.arrow),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 4,
          child: IgnorePointer(
            child: Text(
              '${widget.index + 1}',
              style: const TextStyle(color: AppColors.arrow, fontSize: 10),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBack(String categoryTitle) {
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
                      text: level == 'none' ? 'None' : level,
                      background: AppColors.text2,
                      foreground: AppColors.primary,
                    ),
                    _Badge(
                      text: phrase.mainCategoryId == 2 ? 'جمله' : 'عبارت',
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
                        child: Text(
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
                                    ? 'معنی فارسی هنوز ثبت نشده'
                                    : 'در حال بارگذاری معنی…');
                            return Text(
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
                                  child: Text(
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
                      Text(
                        'تکرار اول: ${phrase.firstRepeat} • حلقه: ${phrase.repeat}',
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
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.flip, size: 14, color: AppColors.text2),
                      SizedBox(width: 4),
                      Text(
                        'برای برگشت روی کارت بزن',
                        textDirection: TextDirection.rtl,
                        maxLines: 1,
                        style: TextStyle(
                          color: AppColors.text2,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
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
    final isCurrent = provider.manualPhraseId == phrase.id;

    return SizedBox(
      height: 140,
      child: Stack(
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
                  child: const Icon(
                    Icons.play_arrow,
                    // Web play icon is 60px inside the 64px circle.
                    color: Color(0xFFACEDEd),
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
                  // Web: amber (#ffc107) pause icon while the second
                  // voice is playing, play icon otherwise.
                  child: Icon(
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
                              ? position.inMilliseconds.toDouble().clamp(
                                  0,
                                  maxMs,
                                )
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
      child: Text(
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

class _RepeatRow extends StatelessWidget {
  final String label;
  final int value;

  const _RepeatRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.repeat, size: 14, color: Color(0xFF666666)),
        if (label.isNotEmpty) ...[
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(color: Color(0xFF666666), fontSize: 12),
          ),
        ],
        const SizedBox(width: 4),
        Text(
          '$value',
          style: const TextStyle(fontSize: 12, color: AppColors.navy),
        ),
      ],
    );
  }
}
