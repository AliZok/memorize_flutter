import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import 'category_icon.dart';
import 'playlist_thumb.dart';
import 'fa_text.dart';

// Item 4 (Ali, 18 Dec 2026): the playlist button is a dropdown
// showing only the playlists, each with its picture/icon. One
// option, «نمای کلی پلی‌لیست», opens the overall playlist tray
// (which slides in from the right). Picking a playlist makes it
// the active playlist, exactly like tapping it in the tray did.
// Square 48x48 button, ~7px radius, dark menu like the level and
// controls dropdowns.
class PlaylistDropdownButton extends StatelessWidget {
  final VoidCallback onOpenOverview;

  /// Square size; 51 on the player bar (Ali, 25 Dec 2026),
  /// matching the prev/next side buttons and web mobile.
  final double size;

  /// On the player bar the menu must open upward, clear of the
  /// bottom nav.
  final bool menuAbove;

  /// Small chevron badge so the square reads as a dropdown.
  final bool showChevron;

  const PlaylistDropdownButton({
    super.key,
    required this.onOpenOverview,
    this.size = 48,
    this.menuAbove = false,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final selected = provider.selectedPlaylist;
    // While a playlist switch is loading its phrases, this
    // button spins in place and ignores repeat taps (Ali,
    // 18 Dec 2026). The menu item itself is gone by then, so
    // the button is the control that carries the spinner.
    final switching = provider.isAnyPlaylistSelectPending;
    // No cover picture (Ali, 30 Dec 2026): the bare icon did not
    // read as a button on the play page, so the no-cover state
    // gets a clear button face below. Same icon PlaylistThumb
    // would show: the matching category's icon, else queue_music.
    final hasCover =
        selected != null &&
        selected.image != null &&
        selected.image!.isNotEmpty;
    IconData noCoverIcon = Icons.queue_music;
    if (selected != null && !hasCover) {
      for (final c in provider.categories) {
        if (c.title.trim().toLowerCase() ==
            selected.title.trim().toLowerCase()) {
          noCoverIcon = categoryIcon(c.id);
          break;
        }
      }
    }

    return Tooltip(
      richMessage: WidgetSpan(child: FaText(S.of(context).playlists)),
      child: PopupMenuButton<int>(
        tooltip: '',
        enabled: !switching,
        color: const Color(0x73000000),
        offset: menuAbove ? const Offset(0, 0) : const Offset(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        // -1 is the overall-playlist-tray option; any other value
        // is a playlist id to make active.
        onSelected: (value) {
          if (value == -1) {
            onOpenOverview();
            return;
          }
          for (final p in provider.playlists) {
            if (p.id == value) {
              provider.selectPlaylist(p);
              break;
            }
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem<int>(
            value: -1,
            child: Row(
              children: [
                Icon(Icons.grid_view, size: 20, color: AppColors.primary),
                SizedBox(width: 10),
                FaText(
                  S.of(context).playlistOverview,
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          if (provider.playlists.isEmpty)
            PopupMenuItem<int>(
              enabled: false,
              child: FaText(
                S.of(context).noPlaylistsYet,
                style: TextStyle(color: AppColors.primary),
              ),
            ),
          ...provider.playlists.map((p) {
            final active = selected?.id == p.id;
            // Level badge (Ali, 23 Dec 2026), same label as the
            // playlist tray card; null for manual/empty playlists.
            final levelLabel = provider.playlistLevelLabel(p);
            return PopupMenuItem<int>(
              value: p.id,
              child: Row(
                children: [
                  PlaylistThumb(playlist: p, size: 32),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: FaText(
                      p.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: active ? AppColors.arrow : AppColors.primary,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (levelLabel != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.arrow),
                      ),
                      child: FaText(
                        levelLabel,
                        style: const TextStyle(
                          color: AppColors.arrow,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                  if (active) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.check, size: 16, color: AppColors.arrow),
                  ],
                ],
              ),
            );
          }),
        ],
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            // No-cover: radius 12 and the active play button's
            // soft sky shadow, no border/ring, exactly like the
            // adjacent dock controls. With a cover, unchanged.
            borderRadius: BorderRadius.circular(hasCover ? 7 : 12),
            border: hasCover
                ? Border.all(color: const Color(0xA6C6FF50), width: 1.5)
                : null,
            boxShadow: hasCover
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x7386D4F8),
                      blurRadius: 22,
                      offset: Offset(0, 8),
                    ),
                  ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (selected != null && hasCover)
                PlaylistThumb(playlist: selected, size: size)
              else
                _NoCoverPlaylistFace(icon: noCoverIcon, size: size),
              if (switching)
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0x66000000),
                    borderRadius: BorderRadius.circular(hasCover ? 7 : 12),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.checkOn,
                      ),
                    ),
                  ),
                ),
              if (showChevron)
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: const BoxDecoration(
                      color: Color(0xB3111B1F),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.expand_more,
                      size: 13,
                      color: AppColors.secondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Button face for a playlist with no cover picture (Ali,
// 30 Dec 2026): «فقط یه آیکون نشون میده و انگار دکمه نیست...
// اون رو یه دکمه نشون بده با اون آیکون». Same square size and
// position as the cover version; sky -> mint gradient and navy
// icon like the active play/shuffle dock buttons beside it.
// Hover deepens the gradient, pressing also scales it down a
// touch. Listener/MouseRegion only observe the pointer, so the
// PopupMenuButton above still owns the tap and opens the menu
// exactly as before.
class _NoCoverPlaylistFace extends StatefulWidget {
  final IconData icon;
  final double size;

  const _NoCoverPlaylistFace({required this.icon, required this.size});

  @override
  State<_NoCoverPlaylistFace> createState() => _NoCoverPlaylistFaceState();
}

class _NoCoverPlaylistFaceState extends State<_NoCoverPlaylistFace> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _pressed;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: active
                    ? const [AppColors.checkOn, AppColors.secondary]
                    : const [AppColors.secondary, AppColors.primary],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              widget.icon,
              color: const Color(0xFF123A63),
              size: widget.size * 0.61,
            ),
          ),
        ),
      ),
    );
  }
}
