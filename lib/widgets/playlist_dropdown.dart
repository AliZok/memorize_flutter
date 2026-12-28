import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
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
          const PopupMenuItem<int>(
            value: -1,
            child: Row(
              children: [
                Icon(Icons.grid_view, size: 20, color: AppColors.primary),
                SizedBox(width: 10),
                FaText(
                  'نمای کلی پلی‌لیست',
                  textDirection: TextDirection.rtl,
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
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected != null
                  ? const Color(0xA6C6FF50)
                  : const Color(0x473988B6),
              width: 1.5,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (selected != null)
                PlaylistThumb(playlist: selected, size: size)
              else
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0x4CFFFFFF),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Icon(
                    Icons.queue_music,
                    color: Color(0xFF3988B6),
                    size: 28,
                  ),
                ),
              if (switching)
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0x66000000),
                    borderRadius: BorderRadius.circular(7),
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
