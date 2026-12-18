import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../models/playlist.dart';
import '../providers/app_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import 'category_icon.dart';

// Small square picture of a playlist (Ali, 18 Dec 2026): used in
// the playlist dropdown, the action toast and wherever a playlist
// is shown small. The playlist's own image wins; a playlist made
// from a category (same name, item 6) falls back to that
// category's icon — category icons become pictures, and the
// playlist model only stores an image, so the icon is matched by
// name at display time. Anything else gets the music icon.
class PlaylistThumb extends StatelessWidget {
  final Playlist playlist;
  final double size;

  const PlaylistThumb({super.key, required this.playlist, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final image = playlist.image;
    if (image != null && image.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: CachedNetworkImage(
          imageUrl: SupabaseService.getPublicUrl(image),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => _iconBox(context),
        ),
      );
    }
    return _iconBox(context);
  }

  Widget _iconBox(BuildContext context) {
    final categories = context.watch<AppProvider>().categories;
    IconData icon = Icons.queue_music;
    for (final c in categories) {
      if (c.title.trim().toLowerCase() ==
          playlist.title.trim().toLowerCase()) {
        icon = categoryIcon(c.id);
        break;
      }
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0x945AB3D0),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icon, color: AppColors.text2, size: size * 0.58),
    );
  }
}
