import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../models/playlist.dart';
import '../providers/app_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/category_icon.dart';
import '../widgets/phrase_card.dart';

class PlaylistTray extends StatefulWidget {
  final VoidCallback onClose;

  const PlaylistTray({super.key, required this.onClose});

  @override
  State<PlaylistTray> createState() => _PlaylistTrayState();
}

class _PlaylistTrayState extends State<PlaylistTray> {
  bool _creating = false;
  final _titleController = TextEditingController();
  File? _cover;
  Playlist? _pendingDelete;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return Material(
      color: AppColors.secondary,
      child: SafeArea(
        child: Column(
          children: [
            // Item 4 (Ali, 18 Dec 2026): back button — the tray
            // slides back out to the right, returning to the
            // previous place (word display or categories tray).
            Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, left: 8),
                child: Material(
                  color: AppColors.closePink,
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    onTap: widget.onClose,
                    borderRadius: BorderRadius.circular(7),
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.arrow_back, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x38EBFFFC),
                    borderRadius: BorderRadius.circular(12),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_creating) _draftCard(provider),
                          ...provider.playlists.map(
                            (p) => _playlistCard(provider, p),
                          ),
                        ],
                      ),
                      if (provider.playlists.isEmpty && !_creating)
                        const Padding(
                          padding: EdgeInsets.all(28),
                          child: Text(
                            'No playlists yet — press + to create your first one',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.navy,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (provider.selectedPlaylist != null) ...[
                        const SizedBox(height: 16),
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(
                                text: 'Playlist: ',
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
                        const SizedBox(height: 8),
                        if (provider.playlistPhrases.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'This playlist is empty',
                              style: TextStyle(color: AppColors.navy),
                            ),
                          )
                        else
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  // Taller since the repeat inputs joined the card.
                                  childAspectRatio: 0.50,
                                  // Web .my-album-wrap on mobile: gap 8px.
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                            itemCount: provider.playlistPhrases.length,
                            itemBuilder: (context, index) {
                              return PhraseCard(
                                phrase: provider.playlistPhrases[index],
                                index: index,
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
    );
  }

  Widget _draftCard(AppProvider provider) {
    return SizedBox(
      width: (MediaQuery.of(context).size.width / 2) - 20,
      child: GestureDetector(
        onTap: () async {
          final file = await ImagePicker().pickImage(
            source: ImageSource.gallery,
            imageQuality: 70,
          );
          if (file != null) setState(() => _cover = File(file.path));
        },
        child: Container(
          height: 130,
          decoration: BoxDecoration(
            color: const Color(0xCC5AB3D0),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.lime, width: 2),
            image: _cover != null
                ? DecorationImage(image: FileImage(_cover!), fit: BoxFit.cover)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_cover == null) ...[
                const Icon(
                  Icons.add_photo_alternate,
                  color: Colors.white,
                  size: 40,
                ),
                const Text(
                  'Click to upload',
                  style: TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
              Padding(
                padding: const EdgeInsets.all(6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _titleController,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Playlist name',
                          hintStyle: TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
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
                          : const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 18,
                            ),
                      onPressed: provider.isBusy
                          ? null
                          : () async {
                              final title = _titleController.text.trim();
                              if (title.isEmpty) return;
                              try {
                                await provider.createNewPlaylist(title, _cover);
                              } catch (_) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not create the playlist.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              setState(() {
                                _creating = false;
                                _cover = null;
                                _titleController.clear();
                              });
                            },
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 18,
                      ),
                      // No cancelling the draft mid-creation.
                      onPressed: provider.isCreatingPlaylist
                          ? null
                          : () => setState(() {
                              _creating = false;
                              _cover = null;
                              _titleController.clear();
                            }),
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

  // A playlist made from a category (same name) shows that
  // category's icon until it has a picture of its own.
  Widget _placeholderIcon(AppProvider provider, Playlist playlist) {
    for (final c in provider.categories) {
      if (c.title.trim().toLowerCase() == playlist.title.trim().toLowerCase()) {
        return Icon(categoryIcon(c.id), size: 48, color: AppColors.text2);
      }
    }
    return const Text('🎵', style: TextStyle(fontSize: 32));
  }

  Widget _playlistCard(AppProvider provider, Playlist playlist) {
    final active = provider.selectedPlaylist?.id == playlist.id;
    final empty = provider.isPlaylistEmpty(playlist);
    final asking = _pendingDelete?.id == playlist.id;
    // In-place spinners (Ali, 18 Dec 2026): switching to this
    // playlist spins on its card; deleting it spins on the
    // confirm tick. The card ignores taps while either runs.
    final selecting = provider.isPlaylistSelectPending(playlist.id);
    final deleting = provider.isPlaylistDeletePending(playlist.id);

    return GestureDetector(
      onTap: selecting || deleting
          ? null
          : () => provider.selectPlaylist(playlist),
      child: AnimatedScale(
        scale: active ? 1 : 0.6,
        duration: const Duration(milliseconds: 200),
        child: SizedBox(
          width: (MediaQuery.of(context).size.width / 2) - 20,
          child: Container(
            height: 130,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              boxShadow: active
                  ? [
                      const BoxShadow(
                        color: AppColors.lime,
                        blurRadius: 0,
                        spreadRadius: 3,
                      ),
                    ]
                  : null,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                playlist.image != null
                    ? CachedNetworkImage(
                        imageUrl: playlist.image!,
                        fit: BoxFit.cover,
                        color: active ? null : Colors.black26,
                        colorBlendMode: active ? null : BlendMode.darken,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      playlist.title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: active ? AppColors.lime : Colors.white,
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
                if (empty)
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: asking
                        ? Row(
                            children: [
                              const Text(
                                'Delete?',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                              IconButton(
                                // Spinner instead of the confirm
                                // tick while deleting (Ali, 18 Dec
                                // 2026). Guests never reach pending:
                                // deletePlaylist shows the login
                                // notice immediately and this row
                                // closes as before.
                                icon: deleting
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                onPressed: deleting
                                    ? null
                                    : () async {
                                        await provider.deletePlaylist(playlist);
                                        if (mounted) {
                                          setState(() => _pendingDelete = null);
                                        }
                                      },
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                onPressed: deleting
                                    ? null
                                    : () =>
                                          setState(() => _pendingDelete = null),
                              ),
                            ],
                          )
                        : IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: Colors.white,
                              size: 16,
                            ),
                            onPressed: () =>
                                setState(() => _pendingDelete = playlist),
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
