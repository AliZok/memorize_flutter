import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../models/category.dart';
import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/phrase_card.dart';
import '../widgets/quick_recorder_sheet.dart';
import '../widgets/search_box.dart';
import 'admin_users_screen.dart';
import 'login_screen.dart';
import 'phrase_creator_panel.dart';
import 'quiz_screen.dart';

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
  bool _searchHidden = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _searchFocusNode.addListener(() {
      // Always show the search box while the user is typing in it.
      if (_searchFocusNode.hasFocus && _searchHidden) {
        setState(() => _searchHidden = false);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  // Like the web (goSearchBaby): the search box slides up out of the
  // way when the list scrolls down, and comes back when scrolling up.
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final direction =
        _scrollController.position.userScrollDirection;
    if (direction == ScrollDirection.reverse &&
        _scrollController.offset > 60 &&
        !_searchHidden &&
        !_searchFocusNode.hasFocus) {
      setState(() => _searchHidden = true);
    } else if (direction == ScrollDirection.forward && _searchHidden) {
      setState(() => _searchHidden = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final auth = context.watch<AuthProvider>();
    final selected = provider.selectedPlaylist;
    final canManage = auth.canManage;

    return Material(
      color: AppColors.secondary,
      child: SafeArea(
        // Web: the tray buttons are FIXED stacks floating over the content —
        // left stack at left:5 (upload 5, settings 60, recorder 108, quiz
        // 160, account 212) and close top 8 / playlist picker top 64 at
        // right:8 — while the content (search, category select, phrase
        // grid) flows underneath.
        child: Stack(
          children: [
            Column(
              children: [
                // Search box: slides up when the list scrolls down.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  height: _searchHidden ? 0 : 68,
                  child: ClipRect(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(56, 8, 58, 0),
                          child: SearchBox(
                            value: provider.searchPhrase,
                            onChanged: provider.setSearchPhrase,
                            focusNode: _searchFocusNode,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                // Web mobile: the category select is a narrow centered
                // trigger, max-width min(240px, 100vw - 130px).
                _NarrowCenter(child: _CategorySelect(provider: provider)),
                if (provider.selectedPhraseCategory != null) ...[
                  const SizedBox(height: 10),
                  _NarrowCenter(
                    child: _PhraseSentenceSwitch(provider: provider),
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child: provider.searchPhrase.isNotEmpty &&
                          provider.libraryPhrases.isEmpty
                      ? Center(
                          child: Text(
                            'No phrases found matching "${provider.searchPhrase}"',
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      : GridView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            childAspectRatio: 0.62,
                            // Web .my-album-wrap on mobile: gap 8px.
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                          itemCount: provider.libraryPhrases.length,
                          itemBuilder: (context, index) {
                            return PhraseCard(
                              phrase: provider.libraryPhrases[index],
                              index: index,
                            );
                          },
                        ),
                ),
              ],
            ),
            // Left fixed stack: upload 5, settings 60, recorder 108,
            // quiz 160, account 212 (48px buttons, 52px pitch — same
            // fixed slots as the web tray; hidden manager buttons leave
            // their slot empty instead of shifting the rest up).
            if (canManage)
              Positioned(
                top: 5,
                left: 5,
                child: _TrayIconButton(
                  icon: Icons.upload,
                  onTap: () => _openCreator(context),
                ),
              ),
            Positioned(
              top: 60,
              left: 5,
              child: _TrayIconButton(
                icon: Icons.menu,
                onTap: () => _openRandomMenu(context, provider),
              ),
            ),
            if (canManage)
              Positioned(
                top: 108,
                left: 5,
                child: _TrayIconButton(
                  icon: Icons.mic,
                  color: const Color(0xFFFFADE2),
                  iconColor: Colors.white,
                  onTap: () => _openQuickRecorder(context),
                ),
              ),
            Positioned(
              top: 160,
              left: 5,
              child: _TrayIconButton(
                icon: Icons.quiz,
                color: AppColors.loadingStart,
                onTap: () => _openQuiz(context),
              ),
            ),
            Positioned(
              top: 212,
              left: 5,
              child: _TrayIconButton(
                icon: auth.isLoggedIn ? Icons.account_circle : Icons.login,
                color: AppColors.navyDeep,
                onTap: () => _openAccount(context, auth),
              ),
            ),
            // Right fixed stack: close at top 8, playlist picker at top 64.
            Positioned(
              top: 8,
              right: 8,
              child: Column(
                children: [
                  _TrayIconButton(
                    icon: Icons.close,
                    color: AppColors.closePink,
                    onTap: widget.onClose,
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: widget.onOpenPlaylist,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xB8FFFFFF), Color(0x73EBFFFC)],
                        ),
                        border: Border.all(
                          color: selected != null
                              ? const Color(0xA6C6FF50)
                              : const Color(0x473988B6),
                          width: 1.5,
                        ),
                        image: selected?.image != null
                            ? DecorationImage(
                                image: CachedNetworkImageProvider(
                                    selected!.image!),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: selected?.image == null
                          ? const Icon(Icons.queue_music,
                              color: Color(0xFF3988B6), size: 28)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openCreator(BuildContext context, {File? initialVoiceFile}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          PhraseCreatorPanel(initialVoiceFile: initialVoiceFile),
    );
  }

  // The mic records directly (like the web VoiceRecorder): the sheet
  // starts recording at once; on stop the take can be saved or used as
  // a phrase voice.
  Future<void> _openQuickRecorder(BuildContext context) async {
    final file = await showModalBottomSheet<File>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const QuickRecorderSheet(),
    );
    if (file != null && context.mounted) {
      _openCreator(context, initialVoiceFile: file);
    }
  }

  void _openQuiz(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => const QuizScreen(),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  void _openAccount(BuildContext context, AuthProvider auth) {
    if (!auth.isLoggedIn) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.primary,
      builder: (ctx) {
        return SafeArea(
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
                Text(
                  'Role: ${auth.role ?? 'client'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF5C6B8A)),
                ),
                const SizedBox(height: 16),
                if (auth.isBoss)
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AdminUsersScreen(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.loadingStart,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      child: const Text('Manage users'),
                    ),
                  ),
                if (auth.isBoss) const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: OutlinedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await auth.signOut();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: const BorderSide(color: AppColors.navy),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    child: const Text('Sign out'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openRandomMenu(BuildContext context, AppProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.primary,
        content: TextButton(
          onPressed: () {
            provider.toggleRandom();
            Navigator.pop(ctx);
          },
          style: TextButton.styleFrom(
            backgroundColor:
                provider.isRandom ? AppColors.accent : Colors.transparent,
            foregroundColor:
                provider.isRandom ? Colors.white : AppColors.navy,
          ),
          child: const Text('RANDOMLY'),
        ),
      ),
    );
  }
}

/// Web mobile constraint for the category select and the phrase/sentence
/// switch: a narrow centered strip, max-width min(240px, 100vw - 130px).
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
  final Color iconColor;

  const _TrayIconButton({
    required this.icon,
    required this.onTap,
    this.color = Colors.indigo,
    this.iconColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      // Web tray icon buttons are plain Vuetify icon buttons (4px radius),
      // elevation 16 like the web upload/settings buttons.
      borderRadius: BorderRadius.circular(4),
      elevation: 16,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, color: iconColor),
        ),
      ),
    );
  }
}

class _CategorySelect extends StatelessWidget {
  final AppProvider provider;
  const _CategorySelect({required this.provider});

  @override
  Widget build(BuildContext context) {
    final selected = provider.selectedPhraseCategory;
    return GestureDetector(
      onTap: () => _open(context),
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 7, 10, 7),
        decoration: BoxDecoration(
          color: const Color(0x4CFFFFFF),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0x473988B6)),
        ),
        child: Row(
          children: [
            _thumb(selected),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Category',
                      style:
                          TextStyle(fontSize: 10, color: Color(0xFF047AAE))),
                  Text(
                    selected == null
                        ? 'Choose one…'
                        : (selected.id == -1 ? 'None' : selected.title),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navyDeep,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.keyboard_arrow_down, color: Color(0xFF3988B6)),
          ],
        ),
      ),
    );
  }

  Widget _thumb(Category? selected) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: 34,
        height: 34,
        child: selected?.image != null
            ? CachedNetworkImage(imageUrl: selected!.image!, fit: BoxFit.cover)
            : Container(
                color: const Color(0x945AB3D0),
                alignment: Alignment.center,
                child: Text(selected?.id == -1 ? '📄' : '📁',
                    style: const TextStyle(fontSize: 16)),
              ),
      ),
    );
  }

  void _open(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.primary,
      builder: (ctx) {
        return ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Text('📄', style: TextStyle(fontSize: 22)),
              title: const Text('None'),
              onTap: () {
                provider.selectNoCategory();
                Navigator.pop(ctx);
              },
            ),
            ...provider.categories.map(
              (c) => ListTile(
                leading: c.image != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: CachedNetworkImage(
                            imageUrl: c.image!,
                            width: 34,
                            height: 34,
                            fit: BoxFit.cover),
                      )
                    : const Text('📁', style: TextStyle(fontSize: 22)),
                title: Text(c.title),
                selected: provider.selectedPhraseCategory?.id == c.id,
                onTap: () {
                  provider.selectPhraseCategory(c);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        );
      },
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
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: provider.mainCategories.map((mc) {
          final active = provider.selectedMainCategory?.id == mc.id;
          return Expanded(
            child: GestureDetector(
              onTap: () => provider.selectMainCategory(mc),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.center,
                padding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                decoration: BoxDecoration(
                  // Web .toggle-btn.active: white text on #3988b6.
                  color: active ? const Color(0xFF3988B6) : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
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
