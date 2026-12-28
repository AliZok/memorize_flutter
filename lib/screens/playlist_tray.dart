import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../models/playlist.dart';
import '../providers/app_provider.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_logo.dart';
import '../widgets/app_notice.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/delete_button.dart';
import '../widgets/page_title.dart';
import '../widgets/phrase_card.dart';

class PlaylistTray extends StatefulWidget {
  final VoidCallback onClose;
  // Empty playlist sends the user to the عبارات page to
  // fill it from there (Ali, 27 Dec 2026).
  final VoidCallback? onGoToPhrases;
  // Small-logo tap goes home (Ali, 28 Dec 2026).
  final VoidCallback? onGoHome;

  const PlaylistTray({
    super.key,
    required this.onClose,
    this.onGoToPhrases,
    this.onGoHome,
  });

  @override
  State<PlaylistTray> createState() => _PlaylistTrayState();
}

class _PlaylistTrayState extends State<PlaylistTray> {
  bool _creating = false;
  // Phrases stay hidden until a playlist is tapped, like the
  // عبارات page where tapping a category reveals its words
  // (Ali, 26 Dec 2026). Null = only the playlists are shown.
  int? _revealedPlaylistId;
  final _titleController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = S.of(context);

    return Material(
      // Warm playlist identity, unlike the sky Categories page
      // (Ali, 25 Dec 2026); identical stops on mobile web.
      color: AppColors.playlistBgStart,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0, 0.52, 1],
            colors: [
              AppColors.playlistBgStart,
              AppColors.playlistBgMid,
              AppColors.playlistBgEnd,
            ],
          ),
        ),
        child: SafeArea(
          bottom: true,
          child: Column(
            children: [
              // Centred shared page title (Ali, 26 Dec 2026),
              // same size/spacing as every page. No playlist
              // dropdown on the Playlists page itself — it is
              // redundant here (Ali, 26 Dec 2026); the dropdown
              // stays on the player bar. No back/close button —
              // every page lives in the bottom nav now.
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Stack(
                  children: [
                    PageTitle(s.playlists),
                    // Small logo on every page (Ali, 28 Dec
                    // 2026): top-left of the title row, the
                    // centred title stays clear of it. Tap
                    // goes home.
                    Positioned(
                      left: 4,
                      top: 0,
                      child: AppLogo(
                        onTap: widget.onGoHome ?? widget.onClose,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.playlistPanel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x8CFFFFFF)),
                    ),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Material(
                            color: AppColors.addPlaylist,
                            borderRadius: BorderRadius.circular(4),
                            elevation: 6,
                            child: InkWell(
                              onTap: () {
                                if (!provider.isLoggedIn) {
                                  provider.showLoginNotice();
                                  return;
                                }
                                setState(() => _creating = true);
                              },
                              borderRadius: BorderRadius.circular(4),
                              child: const SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  Icons.add,
                                  color: Color(0xFF122382),
                                  size: 28,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Same arrangement as the categories page
                        // (Ali, 23 Dec 2026): 2-column square grid,
                        // 12px spacing, square cards.
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 2,
                          childAspectRatio: 1,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          children: [
                            if (_creating) _draftCard(provider),
                            ...provider.playlists.map(
                              (p) => _playlistCard(provider, p),
                            ),
                          ],
                        ),
                        if (provider.playlists.isEmpty && !_creating)
                          Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              s.noPlaylistsYet,
                              textAlign: s.align,
                              style: TextStyle(
                                color: AppColors.navy,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        // Words appear only after tapping that
                        // playlist (Ali, 26 Dec 2026); before any
                        // tap, and after tapping it again, only
                        // the playlists themselves are shown.
                        if (provider.selectedPlaylist != null &&
                            _revealedPlaylistId ==
                                provider.selectedPlaylist!.id) ...[
                          const SizedBox(height: 16),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: s.playlistPrefix,
                                  style: TextStyle(
                                    color: AppColors.navy,
                                    // Web .phrase-uploaded-label is 600.
                                    fontWeight: FontWeight.w600,
                                    fontSize: 18,
                                  ),
                                ),
                                TextSpan(
                                  text: provider.selectedPlaylist!.title,
                                  style: const TextStyle(
                                    color: AppColors.navyDeep,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 29,
                                  ),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: PageTitle.spacingAfter),
                          if (provider.playlistPhrases.isEmpty)
                            // Empty state (Ali, 27 Dec 2026): say
                            // the playlist is empty and send the
                            // user to عبارات to fill it.
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              child: Column(
                                children: [
                                  Container(
                                    width: 84,
                                    height: 84,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.queue_music,
                                      size: 44,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    s.playlistEmpty,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.navyDeep,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    s.playlistEmptyHint,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.navy,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 56,
                                    child: ElevatedButton.icon(
                                      onPressed: widget.onGoToPhrases,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.saveBtn,
                                        foregroundColor:
                                            const Color(0xFF374F96),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(7),
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      icon: const Icon(Icons.library_books),
                                      label: Text(s.goToPhrases),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    // Taller: playlist cards show the
                                    // repeat counts and the small delete
                                    // button from the start (Ali,
                                    // 28 Dec 2026).
                                    childAspectRatio: 0.42,
                                    // Web .my-album-wrap on mobile: gap 8px.
                                    crossAxisSpacing: 8,
                                    mainAxisSpacing: 8,
                                  ),
                              itemCount: provider.playlistPhrases.length,
                              itemBuilder: (context, index) {
                                final phrase = provider.playlistPhrases[index];
                                return PhraseCard(
                                  key: ValueKey(phrase.id),
                                  phrase: phrase,
                                  index: index,
                                  playlist: provider.selectedPlaylist,
                                );
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _draftCard(AppProvider provider) {
    final s = S.of(context);
    // Picture upload hidden for now: no upload space yet and
    // creating with a picture errors (Ali, 26 Dec 2026).
    // Name-only creation; playlist icon as the cover.
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xCC5AB3D0),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.lime, width: 2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.queue_music, color: Colors.white, size: 48),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _titleController,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: s.playlistName,
                      hintStyle: TextStyle(color: Colors.white70, fontSize: 13),
                      isDense: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  // Spinner instead of the tick while the
                  // playlist is being created (Ali, 18 Dec
                  // 2026); the button stays disabled meanwhile.
                  icon: provider.isCreatingPlaylist
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check, color: Colors.white, size: 18),
                  onPressed: provider.isBusy
                      ? null
                      : () async {
                          final title = _titleController.text.trim();
                          if (title.isEmpty) return;
                          try {
                            await provider.createNewPlaylist(title, null);
                          } catch (_) {
                            if (!mounted) return;
                            showAppNotice(
                              context,
                              message: s.couldNotCreatePlaylist,
                              icon: Icons.error_outline,
                            );
                            return;
                          }
                          setState(() {
                            _creating = false;
                            _titleController.clear();
                          });
                        },
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  // No cancelling the draft mid-creation.
                  onPressed: provider.isCreatingPlaylist
                      ? null
                      : () => setState(() {
                          _creating = false;
                          _titleController.clear();
                        }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // A playlist made from a category (same name) shows that
  // category's icon until it has a picture of its own.
  Widget _placeholderIcon(AppProvider provider, Playlist playlist) {
    for (final c in provider.categories) {
      if (c.title.trim().toLowerCase() == playlist.title.trim().toLowerCase()) {
        return Icon(categoryIcon(c.id), size: 48, color: AppColors.text2);
      }
    }
    // No picture: playlist icon placeholder (Ali, 26 Dec 2026).
    return const Icon(Icons.queue_music, size: 48, color: AppColors.text2);
  }

  Widget _playlistCard(AppProvider provider, Playlist playlist) {
    final active = provider.selectedPlaylist?.id == playlist.id;
    // Level badge (Ali, 23 Dec 2026): a playlist made from a
    // category shows the level of the phrases it was filled with
    // (e.g. Weather -> A2); null for manual/empty playlists.
    final levelLabel = provider.playlistLevelLabel(playlist);
    // In-place spinners (Ali, 18 Dec 2026): switching to this
    // playlist spins on its card; deleting it spins on its
    // delete button (and on the dialog's confirm button). The card ignores taps while either runs.
    final selecting = provider.isPlaylistSelectPending(playlist.id);
    final deleting = provider.isPlaylistDeletePending(playlist.id);

    return GestureDetector(
      onTap: selecting || deleting
          ? null
          : () {
              // Tap reveals this playlist's phrases and makes
              // it the active playlist, as before; tapping the
              // already-revealed playlist again hides its
              // phrases while it stays active (Ali, 26 Dec 2026).
              final reveal = _revealedPlaylistId != playlist.id;
              setState(() => _revealedPlaylistId = reveal ? playlist.id : null);
              if (!active) provider.selectPlaylist(playlist);
            },
      // Active display like a category card: full square card,
      // cyan border when active, darker cover when inactive.
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0x4CFFFFFF),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active ? AppColors.arrow : const Color(0x473988B6),
            width: active ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            playlist.image != null && playlist.image!.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: playlist.image!,
                    fit: BoxFit.contain,
                    color: active ? null : Colors.black26,
                    colorBlendMode: active ? null : BlendMode.darken,
                    errorWidget: (_, _, _) => Container(
                      color: const Color(0x945AB3D0),
                      alignment: Alignment.center,
                      child: _placeholderIcon(provider, playlist),
                    ),
                  )
                : Container(
                    color: const Color(0x945AB3D0),
                    alignment: Alignment.center,
                    child: _placeholderIcon(provider, playlist),
                  ),
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Container(
                color: active
                    ? const Color(0x80000000)
                    : const Color(0x66000000),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  playlist.title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? AppColors.arrow : Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: active ? 18 : 16,
                  ),
                ),
              ),
            ),
            if (selecting)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0x66000000),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AppColors.checkOn),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.checkOn,
                      ),
                    ),
                  ),
                ),
              ),
            if (levelLabel != null)
              Positioned(
                bottom: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x8C000000),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.arrow),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.layers,
                        size: 13,
                        color: AppColors.arrow,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        levelLabel,
                        style: const TextStyle(
                          color: AppColors.arrow,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // Delete is always available, even when the
            // playlist has words (Ali, 21 Dec 2026, mirroring
            // the web): tapping it opens the beautiful confirm
            // dialog with the exact word count, and only a
            // confirm deletes the links, then the playlist.
            Positioned(
              bottom: 4,
              right: 4,
              // Shared DeleteButton: close-button pink,
              // square 7px corners, spinner while deleting.
              child: DeleteButton(
                loading: deleting,
                onPressed: deleting
                    ? null
                    : () => _confirmDeletePlaylist(provider, playlist),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeletePlaylist(
    AppProvider provider,
    Playlist playlist,
  ) async {
    // Guests get the login notice at once, never a dialog whose
    // confirm would only fail (same as the + button above).
    if (!provider.isLoggedIn) {
      provider.showLoginNotice();
      return;
    }
    final wordCount = provider.playlistWordCount(playlist);
    final s = S.of(context);
    await showBeautifulConfirmDialog(
      context,
      // Default playlist: removing it only takes
      // it out of this account, it stays for everyone else
      // (Ali, 27 Dec 2026). Guests never reach here — they get
      // the login notice above.
      title: playlist.isDefault
          ? (s.fa ? 'از حساب تو برداشته شود؟' : 'Remove from your account?')
          : 'حذف پلی‌لیست؟',
      message: playlist.isDefault
          ? (s.fa
                ? 'پلی‌لیست «${playlist.title}» فقط از حساب تو برداشته '
                      'می‌شود و برای بقیه سر جایش می‌ماند. مطمئنی؟'
                : '"${playlist.title}" will only be removed from your '
                      'account; it stays for everyone else. Sure?')
          : wordCount == 0
          ? 'پلی‌لیست «${playlist.title}» خالی است و حذف می‌شود. مطمئنی؟'
          : 'پلی‌لیست «${playlist.title}» شامل $wordCount کلمه است. '
                'با حذف آن، هر $wordCount کلمه از این پلی‌لیست جدا '
                'می‌شوند. مطمئنی؟',
      confirmLabel: playlist.isDefault ? (s.fa ? 'بردار' : 'Remove') : 'حذف کن',
      cancelLabel: 'انصراف',
      loadingLabel: 'در حال حذف…',
      icon: Icons.delete_outline,
      // SupabaseService.deletePlaylist removes the phrase links
      // first, then the playlist row; the dialog's spinner is
      // already painted before this runs.
      onConfirm: () => provider.deletePlaylist(playlist),
    );
  }
}
