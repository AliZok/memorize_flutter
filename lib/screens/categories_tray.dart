import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/supabase_service.dart';
import '../theme/app_colors.dart';
import '../widgets/category_icon.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/phrase_card.dart';
import '../widgets/playlist_dropdown.dart';
import '../widgets/search_box.dart';
import 'login_screen.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';

// Categories tray, learner-facing, mirroring the current web tray
// (AliZok/Memorize branch `auth`): header row with the level
// dropdown and close button the same size (48x48 on mobile),
// category cards on the next row in a regular grid, Phrase/Sentence
// toggle always present and clickable in every level, strict CEFR
// level filtering in the category area only, category icons with
// image precedence, and a Persian empty state instead of a blank
// tray. No admin entry points: content management is web-only.
class CategoriesTray extends StatefulWidget {
  final VoidCallback onClose;
  final VoidCallback onOpenPlaylist;

  const CategoriesTray({
    super.key,
    required this.onClose,
    required this.onOpenPlaylist,
  });

  @override
  State<CategoriesTray> createState() => _CategoriesTrayState();
}

class _CategoriesTrayState extends State<CategoriesTray> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _searchFocusNode = FocusNode();
  // Item 7 (Ali, 18 Dec 2026): search is a same-size button in
  // the header; tapping it expands the input to its old size,
  // tapping again collapses it. The query (and global results)
  // stay while collapsed; the button stays highlighted.
  bool _searchOpen = false;

  @override
  void dispose() {
    _scrollController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() => _searchOpen = !_searchOpen);
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    } else {
      _searchFocusNode.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final auth = context.watch<AuthProvider>();
    final searching = provider.isSearching;
    final selectedCategory = provider.selectedPhraseCategory;

    return Material(
      color: AppColors.secondary,
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Header row: level dropdown left, close right, both
                // 48x48 on mobile (web .categories-tray-header).
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      _LevelButton(provider: provider),
                      const SizedBox(width: 8),
                      _SearchButton(
                        open: _searchOpen,
                        active: provider.searchPhrase.trim().isNotEmpty,
                        onTap: _toggleSearch,
                      ),
                      const SizedBox(width: 8),
                      // Item 3 (Ali, 18 Dec 2026): the old left-side
                      // button stack covered the words, so random /
                      // quiz / account all live in this ONE dropdown
                      // button now. Same actions, same visibility.
                      _ControlsButton(
                        isRandom: provider.isRandom,
                        isLoggedIn: auth.isLoggedIn,
                        onRandom: provider.toggleRandom,
                        onQuiz: () => _openQuiz(context),
                        onAccount: () => _openAccount(context, auth),
                      ),
                      const SizedBox(width: 8),
                      // Item 4: playlist dropdown (playlists with
                      // their pictures + «نمای کلی پلی‌لیست»).
                      PlaylistDropdownButton(
                        onOpenOverview: widget.onOpenPlaylist,
                      ),
                      const Spacer(),
                      _TrayIconButton(
                        icon: Icons.close,
                        color: Colors.indigo,
                        onTap: widget.onClose,
                      ),
                    ],
                  ),
                ),
                // Expanded search input (old size, max 300 wide);
                // global search behaviour is unchanged.
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: _searchOpen
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                          child: SearchBox(
                            value: provider.searchPhrase,
                            onChanged: provider.setSearchPhrase,
                            focusNode: _searchFocusNode,
                          ),
                        )
                      : const SizedBox(width: double.infinity, height: 4),
                ),
                // Phrase/Sentence toggle: always visible and clickable
                // in every level (it filters the category cards).
                _NarrowCenter(child: _PhraseSentenceSwitch(provider: provider)),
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
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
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

  void _openQuiz(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => const QuizScreen(),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  void _openAccount(BuildContext context, AuthProvider auth) {
    if (!auth.isLoggedIn) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.primary,
      builder: (ctx) {
        // Spinner on the Log out button itself while sign-out runs
        // (Ali, 18 Dec 2026); the sheet closes when it finishes,
        // and stays (button restored) if it fails.
        var signingOut = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    auth.user?.email ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: signingOut
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ProfileScreen(),
                                ),
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.loadingStart,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: const Text('My profile'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: signingOut
                          ? null
                          : () async {
                              setSheetState(() => signingOut = true);
                              try {
                                await WidgetsBinding.instance.endOfFrame;
                                await auth.signOut();
                                if (ctx.mounted) Navigator.pop(ctx);
                              } catch (_) {
                                // Failed: spinner stops, the sheet
                                // and its buttons come back as they
                                // were.
                                setSheetState(() => signingOut = false);
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.navy,
                        side: const BorderSide(color: AppColors.navy),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: signingOut
                          ? const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: LoadingProgressBar(
                                height: 6,
                                rounded: true,
                              ),
                            )
                          : const Text('خروج'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Item 7 (Ali, 18 Dec 2026): search as a square 48x48 button,
/// same size/style as the other header buttons. Highlighted
/// while the input is open or a query is active.
class _SearchButton extends StatelessWidget {
  final bool open;
  final bool active;
  final VoidCallback onTap;

  const _SearchButton({
    required this.open,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final highlighted = open || active;
    return Tooltip(
      message: 'Search',
      child: Material(
        color: highlighted ? const Color(0x8CFFFFFF) : const Color(0x4CFFFFFF),
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: highlighted ? AppColors.lime : const Color(0x473988B6),
                width: highlighted ? 1.5 : 1,
              ),
            ),
            child: const Icon(
              Icons.search,
              size: 24,
              color: AppColors.navyDeep,
            ),
          ),
        ),
      ),
    );
  }
}

/// Item 3 (Ali, 18 Dec 2026): ONE dropdown button holding the
/// controls that used to sit in a left-side stack over the words
/// (random, quiz, account). The tune/menu icon with a small arrow
/// signals that controls live inside. Square 48x48, ~7px radius,
/// same translucent style and dark menu as the level button.
class _ControlsButton extends StatelessWidget {
  final bool isRandom;
  final bool isLoggedIn;
  final VoidCallback onRandom;
  final VoidCallback onQuiz;
  final VoidCallback onAccount;

  const _ControlsButton({
    required this.isRandom,
    required this.isLoggedIn,
    required this.onRandom,
    required this.onQuiz,
    required this.onAccount,
  });

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<String> item(
      String value,
      IconData icon,
      String label, {
      bool checked = false,
    }) {
      return PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: checked ? AppColors.arrow : AppColors.primary,
                fontWeight: checked ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
            if (checked) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check, size: 16, color: AppColors.arrow),
            ],
          ],
        ),
      );
    }

    return Tooltip(
      message: 'Controls',
      child: PopupMenuButton<String>(
        tooltip: 'Controls',
        color: const Color(0x73000000),
        offset: const Offset(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        onSelected: (value) {
          if (value == 'random') onRandom();
          if (value == 'quiz') onQuiz();
          if (value == 'account') onAccount();
        },
        itemBuilder: (context) => [
          item('random', Icons.shuffle, 'Randomly', checked: isRandom),
          item('quiz', Icons.quiz, 'Quiz'),
          item(
            'account',
            isLoggedIn ? Icons.account_circle : Icons.login,
            isLoggedIn ? 'My profile' : 'Login',
            checked: isLoggedIn,
          ),
        ],
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            // Signed in (Ali, 22 Dec 2026): the profile/controls
            // button turns lime-teal with a green dot so it is
            // obvious the user is logged in; guest stays plain.
            gradient: isLoggedIn
                ? const LinearGradient(
                    colors: [AppColors.accent, AppColors.arrow],
                  )
                : null,
            color: isLoggedIn ? null : const Color(0x4CFFFFFF),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: isLoggedIn
                  ? AppColors.accent
                  : const Color(0x473988B6),
              width: isLoggedIn ? 2 : 1,
            ),
            boxShadow: isLoggedIn
                ? const [
                    BoxShadow(
                      color: Color(0x8CCDDC39),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.tune, size: 22, color: AppColors.navyDeep),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: 14,
                  color: Color(0xFF3988B6),
                ),
              ],
              ),
              if (isLoggedIn)
                Positioned(
                  top: 5,
                  right: 5,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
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

/// Level dropdown, mobile adaptation of the web HoverSelect: 48x48
/// button showing only the selected option with a "Level" tooltip;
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
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0x4CFFFFFF),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: const Color(0x473988B6)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                provider.selectedLevelTitle,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDeep,
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 14,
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

/// Narrow centered strip for the phrase/sentence switch (web mobile:
/// max-width min(240px, 100vw - 130px)).
class _NarrowCenter extends StatelessWidget {
  final Widget child;

  const _NarrowCenter({required this.child});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final maxWidth = (width - 130).clamp(120.0, 240.0);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.max(maxWidth, 120)),
        child: child,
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
