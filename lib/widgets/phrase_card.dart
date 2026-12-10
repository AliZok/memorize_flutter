import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../models/phrase.dart';
import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';

class PhraseCard extends StatefulWidget {
  final Phrase phrase;
  final int index;

  const PhraseCard({
    super.key,
    required this.phrase,
    required this.index,
  });

  @override
  State<PhraseCard> createState() => _PhraseCardState();
}

class _PhraseCardState extends State<PhraseCard> {
  bool _renaming = false;
  late final TextEditingController _renameController;

  @override
  void initState() {
    super.initState();
    _renameController = TextEditingController(text: widget.phrase.phrase);
  }

  @override
  void didUpdateWidget(PhraseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phrase.phrase != widget.phrase.phrase) {
      _renameController.text = widget.phrase.phrase;
    }
  }

  @override
  void dispose() {
    _renameController.dispose();
    super.dispose();
  }

  void _saveRename(AppProvider provider) {
    final text = _renameController.text.trim();
    setState(() => _renaming = false);
    if (text.isEmpty || text == widget.phrase.phrase) {
      _renameController.text = widget.phrase.phrase;
      return;
    }
    provider.updatePhraseSettings(widget.phrase, phraseText: text);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final canManage = context.watch<AuthProvider>().canManage;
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
      child: Stack(
        children: [
          Container(
            // Web .my-cart has .some-padding (4px on mobile).
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.cardTint,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Title: managers tap to rename inline (like the web —
                // click the title, edit, Enter to save). Clients keep
                // the old behaviour: tap plays the voice.
                if (_renaming)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _renameController,
                          autofocus: true,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 6, vertical: 4),
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _saveRename(provider),
                          onTapOutside: (_) {
                            setState(() {
                              _renaming = false;
                              _renameController.text = phrase.phrase;
                            });
                          },
                        ),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                            minWidth: 28, minHeight: 28),
                        icon: const Icon(Icons.check,
                            color: Color(0xFF2E7D32), size: 20),
                        onPressed: () => _saveRename(provider),
                      ),
                    ],
                  )
                else
                  GestureDetector(
                    onTap: () {
                      if (canManage) {
                        setState(() {
                          _renameController.text = phrase.phrase;
                          _renaming = true;
                        });
                      } else {
                        provider.playPhraseVoiceManually(phrase);
                      }
                    },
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
                // Web .player-wrap has mb-2 (8px) below the title.
                const SizedBox(height: 8),
                _MiniPlayer(
                  phrase: phrase,
                  imageUrl: imageUrl,
                  hasVoice: phrase.voice != null && phrase.voice!.isNotEmpty,
                  hasSecond: phrase.voiceSecond != null &&
                      phrase.voiceSecond!.isNotEmpty,
                  onPlay: () => provider.playPhraseVoiceManually(phrase),
                  onToggleSecond: () => provider.toggleSecondVoice(phrase),
                ),
                // Web .upload-type-switch has 8px margin above the badges.
                const SizedBox(height: 8),
                Wrap(
                  // Web .category-badge sits 8px after the type badge.
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _Badge(
                      text: phrase.mainCategoryId == 2 ? 'Sentence' : 'Phrase',
                      // Clients learn only: badges are read-only for them.
                      onTap: canManage
                          ? () {
                              provider.updatePhraseSettings(
                                phrase,
                                mainCategoryId:
                                    phrase.mainCategoryId == 1 ? 2 : 1,
                              );
                            }
                          : null,
                    ),
                    _Badge(
                      text: categoryTitle,
                      onTap: canManage
                          ? () => _pickCategory(context, provider)
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _RepeatRow(
                  label: '',
                  value: phrase.firstRepeat,
                  editable: canManage,
                  onChanged: (v) => provider.updatePhraseSettings(phrase,
                      firstRepeat: v),
                ),
                _RepeatRow(
                  label: 'Loop',
                  value: phrase.repeat,
                  editable: canManage,
                  onChanged: (v) =>
                      provider.updatePhraseSettings(phrase, repeat: v),
                ),
                if (canManage)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      icon: const Icon(Icons.more_horiz,
                          color: Color(0xFF3988B6), size: 22),
                      onPressed: () => _confirmDelete(context, provider),
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: () => provider.togglePhraseInPlaylist(phrase),
              child: Icon(
                Icons.check,
                size: 16,
                color: checked ? AppColors.checkOn : const Color(0xFF666666),
              ),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 4,
            child: Text(
              '${widget.index + 1}',
              style: const TextStyle(color: AppColors.arrow, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  void _pickCategory(BuildContext context, AppProvider provider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.primary,
      builder: (ctx) {
        return ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('None'),
              onTap: () {
                provider.updatePhraseSettings(widget.phrase,
                    clearCategory: true);
                Navigator.pop(ctx);
              },
            ),
            ...provider.categories.map(
              (c) => ListTile(
                title: Text(c.title),
                selected: widget.phrase.categoryId == c.id,
                onTap: () {
                  provider.updatePhraseSettings(widget.phrase,
                      categoryId: c.id);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _confirmDelete(BuildContext context, AppProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete'),
        content: Text('Delete "${widget.phrase.phrase}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              provider.deletePhraseFromDatabase(widget.phrase);
              Navigator.pop(ctx);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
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
          ClipRRect(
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
          if (widget.hasVoice)
            Center(
              child: GestureDetector(
                onTap: widget.onPlay,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: Color(0x6917171B),
                    shape: BoxShape.circle,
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
                  decoration: const BoxDecoration(
                    color: Color(0x6917171B),
                    shape: BoxShape.circle,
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
                      final duration =
                          isCurrent ? (durSnap.data ?? Duration.zero) : Duration.zero;
                      final position =
                          isCurrent ? (posSnap.data ?? Duration.zero) : Duration.zero;
                      final maxMs = duration.inMilliseconds.toDouble();
                      final value = _dragValue ??
                          (maxMs > 0
                              ? position.inMilliseconds
                                  .toDouble()
                                  .clamp(0, maxMs)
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
                          inactiveTrackColor:
                              Colors.white.withValues(alpha: 0.45),
                          thumbColor: const Color(0xFF6AADFF),
                        ),
                        child: Slider(
                          value: value,
                          max: maxMs > 0 ? maxMs : 1,
                          onChanged: (v) =>
                              setState(() => _dragValue = v),
                          onChangeEnd: (v) {
                            setState(() => _dragValue = null);
                            provider.seekManual(
                              phrase,
                              Duration(milliseconds: v.round()),
                              isSecond: provider.manualIsSecond &&
                                  provider.manualPhraseId == phrase.id,
                            );
                          },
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
  final VoidCallback? onTap;

  const _Badge({required this.text, this.onTap});

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x4DEBfffc),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: const TextStyle(
              color: Color(0xFF047AAE),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (onTap != null)
            const Icon(Icons.keyboard_arrow_down,
                size: 12, color: Color(0xFF047AAE)),
        ],
      ),
    );
    if (onTap == null) return inner;
    return GestureDetector(onTap: onTap, child: inner);
  }
}

class _RepeatRow extends StatelessWidget {
  final String label;
  final int value;
  final bool editable;
  final ValueChanged<int> onChanged;

  const _RepeatRow({
    required this.label,
    required this.value,
    required this.editable,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.repeat, size: 14, color: Color(0xFF666666)),
        if (label.isNotEmpty) ...[
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(color: Color(0xFF666666), fontSize: 12)),
        ],
        const SizedBox(width: 4),
        if (editable)
          SizedBox(
            width: 32,
            height: 24,
            child: TextFormField(
              initialValue: '$value',
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.navy),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
              ),
              onFieldSubmitted: (v) {
                final n = int.tryParse(v);
                if (n != null && n > 0) onChanged(n);
              },
            ),
          )
        else
          Text(
            '$value',
            style: const TextStyle(fontSize: 12, color: AppColors.navy),
          ),
      ],
    );
  }
}
