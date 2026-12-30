import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../services/language_service.dart';
import '../providers/app_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/category_icon.dart';
import '../widgets/page_title.dart';
import '../models/category.dart';
import '../widgets/phrase_card.dart';
import '../widgets/playlist_thumb.dart';
import '../widgets/search_box.dart';
import '../widgets/fa_text.dart';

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
        bottom: true,
        child: Stack(
          children: [
            Column(
              children: [
                // No close button (Ali, 25 Dec 2026) — every
                // page lives in the bottom nav now.
                // Filter group sticky at the top, directly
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
                // Page title below the other buttons/controls,
                // exactly above the categories, bigger (Ali,
                // 26 Dec 2026). Centred with the shared
                // PageTitle spacing, like every page.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: PageTitle(S.of(context).phrases),
                ),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
            child: Column(
              children: [
                FaText(
                  S
                      .of(context)
                      .searchResultsFor(
                        S.of(context).fa
                            ? _persianDigits(results.length)
                            : '${results.length}',
                        provider.activeSearchQuery,
                      ),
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
                  FaText(
                    S.of(context).showingFirst200,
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
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: FaText(
                      S.of(context).nothingFound,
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
            title: S.of(context).noCategory,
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
            // Playlist button colours active when the category
            // is in one of the user's own playlists (its own
            // category playlist exists, or all its current
            // items are in a playlist); guests never (Ali,
            // 30 Dec 2026).
            category: c,
            hasPlaylist: provider.categoryInOwnPlaylist(c),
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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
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
      message: S.of(context).levelWord,
      child: PopupMenuButton<String>(
        tooltip: S.of(context).levelWord,
        color: const Color(0x73000000),
        offset: const Offset(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        onSelected: provider.setSelectedLevel,
        itemBuilder: (context) => provider.visibleLevelOptions
            .map(
              (o) => PopupMenuItem<String>(
                value: o.value,
                child: FaText(
                  o.value == 'none' ? S.of(context).noneLevel : o.title,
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
              FaText(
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
  // The real category behind the card (null on the pseudo
  // "No Category" card): drives the two-part playlist dropdown.
  final Category? category;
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
    this.category,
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
            if (onTick != null && category != null)
              Positioned(
                top: 6,
                right: 6,
                child: _CategoryPlaylistButton(
                  category: category!,
                  hasPlaylist: hasPlaylist,
                  tickPending: tickPending,
                  onGuestTap: onTick!,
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
                child: FaText(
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
    return Center(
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
            FaText(
              provider.categoriesEmptyText,
              textDirection: TextDirection.rtl,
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
                child: FaText(
                  // Phrase/Sentence toggle translated in
                  // Persian UI (Ali, 26 Dec 2026); English
                  // UI keeps the category titles.
                  S.of(context).fa
                      ? (mc.id == 2
                            ? S.of(context).sentence
                            : S.of(context).phrase)
                      : mc.title.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: S.of(context).fa ? 0 : 0.5,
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

/// Category playlist dropdown (Ali, 30 Dec 2026, web parity):
/// the subdirectory-arrow button on the category card opens a
/// downward white menu in two separated parts — top
/// «پلی‌لیست جدید از این دسته» / «این دسته را پلی‌لیست کن»
/// with the category's own cover (mint-to-light-blue gradient
/// item, same name + cover), then «افزودن به پلی‌لیست موجود»
/// listing every existing playlist with its cover. Guests get
/// no menu: the tap runs the old toggle, which shows the
/// formal login notice first, exactly like the web.
class _CategoryPlaylistButton extends StatelessWidget {
  final Category category;
  final bool hasPlaylist;
  final bool tickPending;
  final VoidCallback onGuestTap;

  const _CategoryPlaylistButton({
    required this.category,
    required this.hasPlaylist,
    required this.tickPending,
    required this.onGuestTap,
  });

  Widget _box(BuildContext context) {
    // In one of the user's playlists: theme active colour
    // fill, navy icon, NO border (Ali, 30 Dec 2026).
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: hasPlaylist ? AppColors.checkOn : const Color(0x66000000),
        borderRadius: BorderRadius.circular(7),
        border: hasPlaylist
            ? null
            : Border.all(
                color: tickPending
                    ? AppColors.checkOn
                    : const Color(0x66FFFFFF),
              ),
        boxShadow: hasPlaylist
            ? const [
                BoxShadow(
                  color: Color(0x6682F2FF),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: tickPending
          ? Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: hasPlaylist ? AppColors.navy : AppColors.checkOn,
                ),
              ),
            )
          : Icon(
              Icons.subdirectory_arrow_right,
              size: 20,
              color: hasPlaylist ? AppColors.navy : Colors.white70,
            ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: FaText(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: Color(0xA60B307B),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = S.of(context);
    // Containing playlist(s) colour active in the open menu
    // (Ali, 30 Dec 2026): the top item when the category
    // playlist already exists, each existing-playlist row
    // holding all the category's current items.
    final containing = provider.ownPlaylistIdsContainingCategory(category);
    final hasCategoryPlaylist = provider.hasOwnCategoryPlaylist(category);
    if (!provider.isLoggedIn || tickPending) {
      return Tooltip(
        richMessage: WidgetSpan(child: FaText(s.goToPlaylist)),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tickPending ? () {} : onGuestTap,
          child: _box(context),
        ),
      );
    }
    return Tooltip(
      richMessage: WidgetSpan(child: FaText(s.goToPlaylist)),
      child: PopupMenuButton<int>(
        tooltip: '',
        color: Colors.white,
        elevation: 12,
        // Opens downward from the button (Ali, 30 Dec 2026),
        // never upward; 244 wide like the web menu.
        offset: const Offset(-210, 40),
        constraints: const BoxConstraints.tightFor(width: 244),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        onSelected: (value) {
          // -1: turn this category into a playlist; otherwise a
          // playlist id to add the whole category to. Loading
          // first: the provider spins this button before work.
          if (value == -1) {
            provider.createCategoryPlaylist(category);
            return;
          }
          for (final pl in provider.playlists) {
            if (pl.id == value) {
              provider.addCategoryToExistingPlaylist(category, pl);
              break;
            }
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem<int>(
            enabled: false,
            padding: EdgeInsets.zero,
            child: _sectionTitle(s.newPlaylistFromCategory),
          ),
          PopupMenuItem<int>(
            value: -1,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: hasCategoryPlaylist
                      ? const [AppColors.checkOn, AppColors.primary]
                      : const [AppColors.primary, Color(0xFFD6F0FD)],
                ),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(
                children: [
                  if (category.image != null && category.image!.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: CachedNetworkImage(
                        imageUrl: SupabaseService.getPublicUrl(category.image),
                        width: 24,
                        height: 24,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => const Icon(
                          Icons.playlist_add,
                          size: 20,
                          color: Color(0x8C0B307B),
                        ),
                      ),
                    )
                  else
                    const Icon(
                      Icons.playlist_add,
                      size: 20,
                      color: Color(0x8C0B307B),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FaText(
                      s.makeCategoryPlaylist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0B307B),
                      ),
                    ),
                  ),
                  if (hasCategoryPlaylist)
                    const Icon(
                      Icons.check_circle,
                      size: 20,
                      color: AppColors.noticeTeal,
                    ),
                ],
              ),
            ),
          ),
          const PopupMenuDivider(height: 8),
          PopupMenuItem<int>(
            enabled: false,
            padding: EdgeInsets.zero,
            child: _sectionTitle(s.addToExistingPlaylist),
          ),
          if (provider.playlists.isEmpty)
            PopupMenuItem<int>(
              enabled: false,
              child: Center(
                child: FaText(
                  s.noPlaylistsYet,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF0B307B),
                  ),
                ),
              ),
            ),
          ...provider.playlists.map((pl) {
            final inThis = containing.contains(pl.id);
            return PopupMenuItem<int>(
              value: pl.id,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                decoration: BoxDecoration(
                  // Containing playlist: active-colour wash,
                  // bold title and a check, no border.
                  color: inThis
                      ? AppColors.checkOn.withValues(alpha: 0.45)
                      : null,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  children: [
                    PlaylistThumb(playlist: pl, size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FaText(
                        pl.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: const Color(0xFF112233),
                          fontWeight: inThis
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (inThis)
                      const Icon(
                        Icons.check_circle,
                        size: 20,
                        color: AppColors.noticeTeal,
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
        child: _box(context),
      ),
    );
  }
}
