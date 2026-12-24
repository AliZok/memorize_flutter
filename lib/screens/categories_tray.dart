import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/category_icon.dart';
import '../widgets/phrase_card.dart';
import '../widgets/search_box.dart';

// Categories tray, learner-facing. Mobile layout (Ali, 24 Dec
// 2026): title-only top bar, sticky filter group (search, level
// dropdown, Phrase/Sentence toggle) directly above the grid,
// square category cards, strict CEFR level filtering in the
// category area only, category icons with image precedence, and
// a Persian empty state instead of a blank tray. Frequent
// destinations live in the bottom nav. No admin entry points:
// content management is web-only.
class CategoriesTray extends StatefulWidget {
  final VoidCallback onClose;

  const CategoriesTray({super.key, required this.onClose});

  @override
  State<CategoriesTray> createState() => _CategoriesTrayState();
}

class _CategoriesTrayState extends State<CategoriesTray> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _searchFocusNode = FocusNode();
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final searching = provider.isSearching;
    final selectedCategory = provider.selectedPhraseCategory;

    return Material(
      color: AppColors.secondary,
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Top bar (Ali, 24 Dec 2026): close top-left with
                // the context title beside it, matching the web
                // mobile view. Quiz / profile / playlists / random
                // moved out of the top corners into the bottom nav
                // and the player bar.
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                  child: Row(
                    children: [
                      _TrayIconButton(
                        icon: Icons.close,
                        color: Colors.indigo,
                        onTap: widget.onClose,
                      ),
                      const SizedBox(width: 4),
                      const Expanded(
                        child: Text(
                          'Categories',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navyDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Filter group sticky under the top bar, directly
                // above the content it filters (Ali, 24 Dec 2026):
                // search full-width, then level dropdown and the
                // Phrase/Sentence toggle side by side. Same
                // widgets and handlers, only relocated.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 48,
                        child: SearchBox(
                          value: provider.searchPhrase,
                          onChanged: provider.setSearchPhrase,
                          focusNode: _searchFocusNode,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _LevelButton(provider: provider)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _PhraseSentenceSwitch(provider: provider),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!searching && selectedCategory != null) ...[
                  const SizedBox(height: 8),
                  _SelectedCategoryBar(
                    title: selectedCategory.title,
                    onBack: provider.clearPhraseCategory,
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(child: _content(provider, searching)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(AppProvider provider, bool searching) {
    if (searching) {
      // Global search: results from every level and both types
      // replace the category area; the selected level, tab and
      // category underneath are untouched, so clearing the box
      // returns to exactly that state.
      final results = provider.searchResults;
      final shown = results.length > 200 ? 200 : results.length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: Column(
                children: [
                  Text(
                    '${_persianDigits(results.length)} نتیجه برای '
                    '"${provider.activeSearchQuery}"',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (results.length > shown)
                    const Text(
                      '۲۰۰ تای اول نمایش داده شد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.text2,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: results.isEmpty
                ? const Center(
                    child: Text(
                      'چیزی پیدا نشد',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : _wordGrid(results, itemCount: shown),
          ),
        ],
      );
    }

    if (provider.selectedPhraseCategory == null) {
      // Category cards only; no word cards render before a click.
      if (!provider.hasVisibleCategories) {
        return _EmptyState(provider: provider);
      }
      final cards = <Widget>[
        if (provider.hasVisibleNoCategoryPhrases)
          _CategoryCard(
            title: 'No Category',
            icon: Icons.folder_outlined,
            image: null,
            active: false,
            onTap: provider.selectNoCategory,
          ),
        ...provider.filteredCategories.map(
          (c) => _CategoryCard(
            title: c.title,
            icon: categoryIcon(c.id),
            image: c.image,
            active: false,
            // Item 6: checkbox switches the category playlist
            // on/off; checked only while it is the active,
            // populated playlist.
            hasPlaylist: provider.isCategoryPlaylistActive(c),
            tickPending: provider.isCategoryTogglePending(c.id),
            onTick: () => provider.toggleCategoryPlaylist(c),
            onTap: () {
              provider.setSearchPhrase('');
              provider.selectPhraseCategory(c);
            },
          ),
        ),
      ];
      return GridView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          // Square cards (Ali, 22 Dec 2026): category pictures
          // are square, so a wider card cropped them.
          childAspectRatio: 1,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: cards.length,
        itemBuilder: (context, index) => cards[index],
      );
    }

    return _wordGrid(provider.libraryPhrases);
  }

  String _persianDigits(int value) {
    const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return value.toString().split('').map((c) => digits[int.parse(c)]).join();
  }

  Widget _wordGrid(List phrases, {int? itemCount}) {
    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        // Taller since the repeat inputs joined the card.
        childAspectRatio: 0.64,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: itemCount ?? phrases.length,
      itemBuilder: (context, index) {
        return PhraseCard(phrase: phrases[index], index: index);
      },
    );
  }
}

/// Level dropdown, mobile adaptation of the web HoverSelect:
/// full flex-width 48dp button in the filter group, showing
/// only the selected option with a "Level" tooltip;
/// tapping slides down a dark translucent panel (near-black, low
/// opacity, mint options, selected option in the site teal).
class _LevelButton extends StatelessWidget {
  final AppProvider provider;
  const _LevelButton({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Level',
      child: PopupMenuButton<String>(
        tooltip: 'Level',
        color: const Color(0x73000000),
        offset: const Offset(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        onSelected: provider.setSelectedLevel,
        itemBuilder: (context) => provider.visibleLevelOptions
            .map(
              (o) => PopupMenuItem<String>(
                value: o.value,
                child: Text(
                  o.title,
                  style: TextStyle(
                    color: provider.selectedLevel == o.value
                        ? AppColors.arrow
                        : AppColors.primary,
                    fontWeight: provider.selectedLevel == o.value
                        ? FontWeight.w800
                        : FontWeight.w500,
                  ),
                ),
              ),
            )
            .toList(),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0x4CFFFFFF),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: const Color(0x473988B6)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                provider.selectedLevelTitle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDeep,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 18,
                color: Color(0xFF3988B6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? image;
  final bool active;
  final VoidCallback onTap;
  // Item 6 checkbox (null on the pseudo "No Category" card,
  // which is not a real category): switches this category's
  // playlist on/off without opening the category. Checked
  // (hasPlaylist) only while that playlist is active.
  final bool hasPlaylist;
  final VoidCallback? onTick;
  // Ali, 18 Dec 2026: while the tick action runs, a spinner
  // shows instead of the tick, inside this same box, and the
  // box ignores repeat taps until it succeeds or fails.
  final bool tickPending;

  const _CategoryCard({
    required this.title,
    required this.icon,
    required this.image,
    required this.active,
    required this.onTap,
    this.hasPlaylist = false,
    this.onTick,
    this.tickPending = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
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
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: image != null && image!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: SupabaseService.getPublicUrl(image),
                          // Never crop the category picture.
                          fit: BoxFit.contain,
                          errorWidget: (_, _, _) => _placeholder(),
                        )
                      : _placeholder(),
                ),
              ],
            ),
            if (onTick != null)
              Positioned(
                top: 6,
                right: 6,
                child: Tooltip(
                  message: 'برو به پلی‌لیست',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Inner gesture wins: the tick never opens
                    // the category. While pending it also absorbs
                    // the tap, so repeat taps do nothing (and
                    // never fall through to the card).
                    onTap: tickPending ? () {} : onTick,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0x66000000),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: hasPlaylist || tickPending
                              ? AppColors.checkOn
                              : const Color(0x66FFFFFF),
                        ),
                      ),
                      // Spinner instead of the tick while the
                      // action runs (Ali, 18 Dec 2026), same
                      // box, tick-sized, in the tick's colour.
                      child: tickPending
                          ? const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppColors.checkOn,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.check,
                              size: 20,
                              color: hasPlaylist
                                  ? AppColors.checkOn
                                  : Colors.white70,
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: const Color(0x945AB3D0),
      alignment: Alignment.center,
      child: Icon(icon, size: 64, color: AppColors.text2),
    );
  }
}

class _SelectedCategoryBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;

  const _SelectedCategoryBar({required this.title, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: GestureDetector(
        onTap: onBack,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0x4CFFFFFF),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: const Color(0x473988B6)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.arrow_back, size: 18, color: Color(0xFF3988B6)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.navyDeep,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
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

/// Empty state: the selected type has nothing at this level yet
/// (web .categories-empty-state), so the toggle never looks dead.
class _EmptyState extends StatelessWidget {
  final AppProvider provider;
  const _EmptyState({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                provider.selectedMainCategoryId == 2
                    ? Icons.article_outlined
                    : Icons.text_fields,
                size: 64,
                color: const Color(0xFF3988B6).withValues(alpha: 0.75),
              ),
              const SizedBox(height: 10),
              Text(
                provider.categoriesEmptyText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.text2,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrayIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  const _TrayIconButton({
    required this.icon,
    required this.onTap,
    this.color = Colors.indigo,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(7),
      elevation: 16,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, color: Colors.white),
        ),
      ),
    );
  }
}

class _PhraseSentenceSwitch extends StatelessWidget {
  final AppProvider provider;
  const _PhraseSentenceSwitch({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0x57F5F5F5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: provider.displayMainCategories.map((mc) {
          final active = provider.selectedMainCategoryId == mc.id;
          return Expanded(
            child: GestureDetector(
              onTap: () => provider.selectMainCategory(mc),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 10,
                ),
                decoration: BoxDecoration(
                  // Web .toggle-btn.active: white text on #3988b6,
                  // square buttons with ~7px curve.
                  color: active ? const Color(0xFF3988B6) : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  boxShadow: active
                      ? [
                          const BoxShadow(
                            color: Color(0x4D3988B6),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  mc.title.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: active ? Colors.white : const Color(0xFF666666),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
