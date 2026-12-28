// Quiz screen, ported from the web
// (AliZok/Memorize, branch master: src/views/TestView.vue).
//
// Flow: setup (pick a scope) -> one question at a time (English word,
// pick the right picture from 4) -> result (score ring, motivational
// message, retry / new quiz / playlist from wrong answers).
//
// Rules, same as the web: up to 10 questions, needs >= 4 phrases with
// pictures, distractors prefer the same category, answers lock with
// green/red feedback, the word is spoken when the question appears and
// the meaning after answering, score = correct - skipped, and every
// answer feeds the SM-2 review engine (see QuizProgressService).
// Quiz audio uses its own player so it never disturbs the main player.
import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../models/phrase.dart';
import '../providers/app_provider.dart';
import '../services/quiz_progress_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_logo.dart';
import '../widgets/hover_select.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/page_title.dart';
import '../providers/auth_provider.dart';
import '../services/language_service.dart';
import '../widgets/submit_button.dart';
import '../utils/quiz_logic.dart';

class _QuizAnswer {
  final int phraseId;
  final bool isCorrect;
  final int? chosenPhraseId;
  final bool skipped;

  const _QuizAnswer({
    required this.phraseId,
    required this.isCorrect,
    this.chosenPhraseId,
    this.skipped = false,
  });
}

class _Feedback {
  final bool isCorrect;
  final int? chosenPhraseId;

  const _Feedback({required this.isCorrect, this.chosenPhraseId});
}

enum _QuizPhase { setup, quiz, result }

class QuizScreen extends StatefulWidget {
  /// Bottom-nav taps other than Quiz: pop back to the player,
  /// which opens that destination (Ali, 24 Dec 2026).
  final ValueChanged<int>? onNavigate;

  const QuizScreen({super.key, this.onNavigate});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen>
    with SingleTickerProviderStateMixin {
  _QuizPhase _phase = _QuizPhase.setup;
  // Bottom nav floats away on empty-space tap (Ali, 25 Dec 2026).
  bool _navVisible = true;
  String _scope = 'all';
  List<QuizQuestion> _quiz = [];
  int _index = 0;
  List<_QuizAnswer?> _answers = [];
  _Feedback? _feedback;
  bool _revealing = false;
  Timer? _revealTimer;
  final AudioPlayer _audioPlayer = AudioPlayer();
  late final AnimationController _shakeController;

  bool _loadingSetup = true;
  String? _error;
  int _poolWithPicture = 0;

  bool _creatingPlaylist = false;
  bool _startingQuiz = false;
  bool _playlistCreated = false;
  String _createdPlaylistTitle = '';

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _refreshSetupInfo();
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _shakeController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  List<Phrase> _scopePool(AppProvider provider) {
    if (_scope == 'all') return provider.phrases;
    if (_scope.startsWith('level:')) {
      final level = _scope.substring('level:'.length);
      // Strict level filter, same as the web quiz: only phrases
      // whose own normalized level matches ('none' included).
      return provider.phrases.where((p) => p.normalizedLevel == level).toList();
    }
    if (_scope.startsWith('playlist:')) {
      final id = int.tryParse(_scope.substring('playlist:'.length));
      if (id == null) return provider.phrases;
      return provider.phrasesForPlaylist(id);
    }
    return provider.phrases;
  }

  int _picturedCount(List<Phrase> pool) => countWithPicture(pool);

  Future<void> _refreshSetupInfo() async {
    // Loading first (Ali's rule): let the loading UI paint before
    // any data work, and only end loading after everything is set.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    final pool = _scopePool(provider);
    if (!mounted) return;
    setState(() {
      _poolWithPicture = countWithPicture(pool);
      _loadingSetup = false;
    });
  }

  Future<void> _playUrl(String? url) async {
    if (url == null || url.isEmpty) return;
    try {
      await _audioPlayer.stop();
      await _audioPlayer.setUrl(url);
      await _audioPlayer.play();
    } catch (_) {
      // Missing/broken voice file: the quiz still works.
    }
  }

  QuizQuestion? get _currentQuestion => _quiz.isEmpty ? null : _quiz[_index];

  bool get _isLast => _index >= _quiz.length - 1;

  int get _correctCount =>
      _answers.whereType<_QuizAnswer>().where((a) => a.isCorrect).length;

  int get _skippedCount =>
      _answers.whereType<_QuizAnswer>().where((a) => a.skipped).length;

  int get _score => _correctCount - _skippedCount;

  int get _correctPercent =>
      _quiz.isEmpty ? 0 : ((_correctCount / _quiz.length) * 100).round();

  List<int> get _wrongPhraseIds => _answers
      .whereType<_QuizAnswer>()
      .where((a) => !a.isCorrect)
      .map((a) => a.phraseId)
      .toList();

  void _showQuestion(int i) {
    setState(() {
      _index = i;
      final a = _answers[i];
      _feedback = a == null
          ? null
          : _Feedback(isCorrect: a.isCorrect, chosenPhraseId: a.chosenPhraseId);
    });
    // The word itself, spoken once per question.
    final q = _currentQuestion;
    if (q != null) {
      unawaited(_playUrl(q.voiceUrl));
    }
  }

  Future<void> _startQuiz() async {
    if (_startingQuiz) return;
    // Loading first (Ali's rule): the progress bar inside the
    // submit button paints before any quiz-building work, and
    // only ends once the quiz stage is on page.
    setState(() {
      _error = null;
      _startingQuiz = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    final pool = _scopePool(provider);
    if (countWithPicture(pool) < minPool) {
      setState(() {
        _error = 'At least 4 phrases with pictures are needed.';
        _startingQuiz = false;
      });
      return;
    }
    setState(() {
      _quiz = buildQuiz(pool);
      _answers = List<_QuizAnswer?>.filled(_quiz.length, null);
      _playlistCreated = false;
      _createdPlaylistTitle = '';
      _phase = _QuizPhase.quiz;
      _startingQuiz = false;
    });
    _showQuestion(0);
  }

  Future<void> _choose(QuizOption option) async {
    if (_feedback != null || _revealing) return;
    final q = _currentQuestion;
    if (q == null || _answers[_index] != null) return;
    final isCorrect = option.phraseId == q.phraseId;
    setState(() {
      _feedback = _Feedback(
        isCorrect: isCorrect,
        chosenPhraseId: option.phraseId,
      );
      _answers[_index] = _QuizAnswer(
        phraseId: q.phraseId,
        isCorrect: isCorrect,
        chosenPhraseId: option.phraseId,
      );
    });
    if (!isCorrect) _shakeController.forward(from: 0);
    // Only test answers drive the spaced-repetition engine.
    await QuizProgressService.recordAnswer(q.phraseId, isCorrect);
    // After answering, speak the MEANING (second voice). Fall back to
    // the word itself when a phrase has no second voice recorded.
    await _playUrl(q.voiceSecondUrl ?? q.voiceUrl);
  }

  // Leaving a question unanswered: first reveal the correct answer,
  // then take the negative mark and move on.
  Future<void> _skipAndGo(int dir) async {
    final q = _currentQuestion;
    if (q == null || _answers[_index] != null || _revealing) return;
    setState(() {
      _revealing = true;
      _feedback = const _Feedback(isCorrect: false, chosenPhraseId: null);
      _answers[_index] = _QuizAnswer(
        phraseId: q.phraseId,
        isCorrect: false,
        skipped: true,
      );
    });
    await QuizProgressService.recordAnswer(q.phraseId, false);
    await _playUrl(q.voiceSecondUrl ?? q.voiceUrl);
    _revealTimer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _revealing = false);
      _audioPlayer.stop();
      if (dir > 0) {
        if (_isLast) {
          setState(() => _phase = _QuizPhase.result);
        } else {
          _showQuestion(_index + 1);
        }
      } else {
        _showQuestion(_index - 1);
      }
    });
  }

  void _goNext() {
    if (_revealing) return;
    if (_feedback == null) {
      unawaited(_skipAndGo(1));
      return;
    }
    _audioPlayer.stop();
    if (_isLast) {
      setState(() => _phase = _QuizPhase.result);
    } else {
      _showQuestion(_index + 1);
    }
  }

  void _goPrev() {
    if (_revealing || _index == 0) return;
    if (_feedback == null) {
      unawaited(_skipAndGo(-1));
      return;
    }
    _audioPlayer.stop();
    _showQuestion(_index - 1);
  }

  Future<void> _createWrongPlaylist() async {
    if (_wrongPhraseIds.isEmpty || _creatingPlaylist) return;
    // Creating a playlist writes user data: guests get the
    // login notice with a Login button instead.
    if (!context.read<AppProvider>().isLoggedIn) {
      context.read<AppProvider>().showLoginNotice();
      return;
    }
    setState(() => _creatingPlaylist = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    try {
      final provider = context.read<AppProvider>();
      final now = DateTime.now();
      final title =
          'Quiz mistakes — ${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final playlist = await provider.createNewPlaylist(title, null);
      await provider.addPhrasesToPlaylist(_wrongPhraseIds, playlist.id);
      if (!mounted) return;
      setState(() {
        _createdPlaylistTitle = title;
        _playlistCreated = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not create the playlist. Try again.');
    } finally {
      if (mounted) setState(() => _creatingPlaylist = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = S.of(context);
    return Scaffold(
      // Same background as the profile page (Ali, 24 Dec 2026).
      backgroundColor: const Color(0xFFEAF8FF),
      // Start Quiz is pinned HERE, in the Scaffold bottom
      // area above the bottom nav — not inside the scrolling
      // setup list, where a Spacer collapsed and the button
      // never reached the bottom (Ali, 26 Dec 2026).
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_phase == _QuizPhase.setup)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SubmitButton(
                onPressed: _loadingSetup || _poolWithPicture < minPool
                    ? null
                    : _startQuiz,
                loading: _startingQuiz,
                child: Text(s.startQuiz),
              ),
            ),
          CollapsibleMobileBottomNav(
            visible: _navVisible,
            child: MobileBottomNav(
              activeIndex: 3,
              isLoggedIn: context.watch<AuthProvider>().isLoggedIn,
              onTap: (index) {
                if (index == 3) return;
                _audioPlayer.stop();
                Navigator.of(context).pop();
                widget.onNavigate?.call(index);
              },
            ),
          ),
          // When the app toolbar slides away, its bottom
          // safe-area inset collapses with it, which dropped
          // this page (Start Quiz / quiz content) UNDER the
          // Android system navigation bar (Ali, 27 Dec 2026).
          // Same fix as the player bar: reserve exactly the
          // system bottom inset, animated in sync with the
          // toolbar, so the page ends AT the phone toolbar —
          // never under it, no dead gap. Toolbar back = its
          // own safe-area inset takes over again.
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
            height: _navVisible ? 0 : MediaQuery.of(context).viewPadding.bottom,
          ),
        ],
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _navVisible = !_navVisible),
        child: SafeArea(
          bottom: true,
          child: Column(
            children: [
              // Small logo on every page (Ali, 28 Dec
              // 2026): its own row above the quiz content
              // in every phase, so it never overlaps the
              // progress bar or titles. Tap goes home,
              // same path as the bottom-nav Home slot.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AppLogo(
                    onTap: () {
                      _audioPlayer.stop();
                      Navigator.of(context).pop();
                      widget.onNavigate?.call(0);
                    },
                  ),
                ),
              ),
              // No small duplicate quiz title above the big
              // one (Ali, 26 Dec 2026): the setup page keeps
              // only the big centred PageTitle.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: switch (_phase) {
                    _QuizPhase.setup => _buildSetup(provider),
                    _QuizPhase.quiz => _buildQuizStage(),
                    _QuizPhase.result => _buildResult(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSetup(AppProvider provider) {
    final s = S.of(context);
    // Manager-only scope (None / hidden playlist) resets for
    // normal/guest users if the role changes while quiz is open.
    if (!provider.canManage &&
        (_scope == 'level:none' ||
            (_scope.startsWith('playlist:') &&
                !provider.playlists.any(
                  (p) => 'playlist:${p.id}' == _scope,
                )))) {
      _scope = 'all';
    }
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              PageTitle(s.quiz, color: AppColors.loadingStart),
              Text(
                s.whichPicture,
                textAlign: s.align,
                style: TextStyle(color: AppColors.loadingStart, fontSize: 15),
              ),
              const SizedBox(height: 34),
              if (_error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEA),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFC62828)),
                  ),
                ),
              HoverSelect(
                height: 52,
                value: _scope,
                loading: _loadingSetup,
                options: [
                  HoverSelectOption(
                    value: 'all',
                    label: s.allPhrases,
                    note: '(${_picturedCount(provider.phrases)})',
                  ),
                  for (final level in ['A1', 'A2', 'B1', 'B2', 'C1'])
                    HoverSelectOption(
                      value: 'level:$level',
                      label: s.level(level),
                      note:
                          '(${_picturedCount(provider.phrases.where((p) => p.normalizedLevel == level).toList())})',
                    ),
                  if (provider.canManage)
                    HoverSelectOption(
                      value: 'level:none',
                      label: s.level('None'),
                      note:
                          '(${_picturedCount(provider.phrases.where((p) => p.normalizedLevel == 'none').toList())})',
                    ),
                  HoverSelectOption(
                    value: 'level:C2',
                    label: s.level('C2'),
                    note: s.comingSoon,
                    disabled: true,
                  ),
                  ...provider.playlists.map(
                    (p) => HoverSelectOption(
                      value: 'playlist:${p.id}',
                      label: s.playlistLabel(p.title),
                      note:
                          '(${_picturedCount(provider.phrasesForPlaylist(p.id))})',
                    ),
                  ),
                ],
                onChanged: (v) {
                  // Loading first, then the data work: the bar below
                  // (and on the clicked option) paints before
                  // _refreshSetupInfo fetches anything.
                  setState(() {
                    _loadingSetup = true;
                    _scope = v;
                  });
                  _refreshSetupInfo();
                },
              ),
              // No sentences under the dropdown (Ali, 26 Dec
              // 2026): the pool-info and need-four lines were
              // removed; only the loading bar stays.
              if (_loadingSetup) ...[
                const SizedBox(height: 12),
                const LoadingProgressBar(rounded: true),
              ],
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuizStage() {
    final q = _currentQuestion;
    if (q == null) return const SizedBox.shrink();
    // Swipe left = next question, swipe right = previous
    // (Ali, 28 Dec 2026), same direction as the home word
    // swipe. Translucent so option taps still land; a real
    // horizontal drag wins the gesture arena over a tap, and
    // _goNext/_goPrev keep their bounds/revealing guards
    // (first question, last -> result, skip logic included).
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -200) {
          _goNext();
        } else if (velocity > 200) {
          _goPrev();
        }
      },
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: (_index + 1) / _quiz.length,
                  color: AppColors.loadingStart,
                  backgroundColor: const Color(0x331F307B),
                  minHeight: 10,
                ),
              ),
              const SizedBox(width: 16),
              Text(
                '${_index + 1} / ${_quiz.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.loadingStart,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xAD111B1F),
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xFF192023),
                  offset: Offset(5, 3),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Text(
              q.wordEnglish,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 40,
                fontWeight: FontWeight.bold,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _SquareIconButton(
            icon: Icons.volume_up,
            color: const Color(0x38424242),
            size: 56,
            onTap: () => _playUrl(q.voiceUrl),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.15,
              ),
              itemCount: q.options.length,
              itemBuilder: (context, i) => _QuizOptionTile(
                option: q.options[i],
                state: _optionState(q.options[i], q),
                shake:
                    _feedback != null &&
                    !_feedback!.isCorrect &&
                    _feedback!.chosenPhraseId == q.options[i].phraseId,
                shakeController: _shakeController,
                onTap: () => _choose(q.options[i]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuizNavButton(
                  icon: Icons.keyboard_double_arrow_left,
                  onTap: _index == 0 || _revealing ? null : _goPrev,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _QuizNavButton(
                  icon: Icons.keyboard_double_arrow_right,
                  onTap: _revealing ? null : _goNext,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  _OptionState _optionState(QuizOption option, QuizQuestion q) {
    if (_feedback == null) return _OptionState.idle;
    if (option.phraseId == q.phraseId) return _OptionState.correct;
    if (option.phraseId == _feedback!.chosenPhraseId) {
      return _OptionState.wrong;
    }
    return _OptionState.dimmed;
  }

  Widget _buildResult() {
    final s = S.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 140,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 140,
                      height: 140,
                      child: CircularProgressIndicator(
                        value: _correctPercent / 100,
                        strokeWidth: 12,
                        color: AppColors.loadingStart,
                        backgroundColor: const Color(0x331F307B),
                      ),
                    ),
                    Text(
                      '$_correctPercent%',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppColors.loadingStart,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                s.correctOf(_correctCount, _quiz.length),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.loadingStart,
                ),
              ),
              Text(
                s.score(_score),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.loadingStart,
                ),
              ),
              if (_skippedCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    s.negative(_skippedCount),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFC62828),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                motivationalMessage(_correctPercent),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.loadingStart,
                  fontSize: 15,
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFC62828)),
                  ),
                ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SubmitButton(
                      onPressed: _startQuiz,
                      loading: _startingQuiz,
                      child: const Icon(Icons.refresh, size: 36),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SubmitButton(
                      onPressed: () {
                        setState(() {
                          _phase = _QuizPhase.setup;
                          _quiz = [];
                          _answers = [];
                          _feedback = null;
                          _loadingSetup = true;
                        });
                        _refreshSetupInfo();
                      },
                      child: const Icon(Icons.add, size: 36),
                    ),
                  ),
                  if (_wrongPhraseIds.isNotEmpty) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: SubmitButton(
                        onPressed: _creatingPlaylist || _playlistCreated
                            ? null
                            : _createWrongPlaylist,
                        loading: _creatingPlaylist,
                        child: const Icon(Icons.playlist_add, size: 36),
                      ),
                    ),
                  ],
                ],
              ),
              if (_playlistCreated)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    s.playlistCreated(_createdPlaylistTitle),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF2E7D32),
                      fontWeight: FontWeight.bold,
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

enum _OptionState { idle, correct, wrong, dimmed }

class _QuizOptionTile extends StatelessWidget {
  final QuizOption option;
  final _OptionState state;
  final bool shake;
  final AnimationController shakeController;
  final VoidCallback onTap;

  const _QuizOptionTile({
    required this.option,
    required this.state,
    required this.shake,
    required this.shakeController,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = switch (state) {
      _OptionState.correct => const Color(0xFF2E7D32),
      _OptionState.wrong => const Color(0xFFFF5252),
      _ => const Color(0x590B307B),
    };
    final tile = Opacity(
      opacity: state == _OptionState.dimmed ? 0.3 : 1,
      child: GestureDetector(
        onTap: state == _OptionState.idle ? onTap : null,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: borderColor, width: 3),
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0B307B).withValues(alpha: 0.2),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
              if (state == _OptionState.correct)
                BoxShadow(
                  color: const Color(0xFF2E7D32).withValues(alpha: 0.4),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
              if (state == _OptionState.wrong)
                BoxShadow(
                  color: const Color(0xFFFF5252).withValues(alpha: 0.4),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: option.imageUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Container(
                    color: const Color(0xFFECEFF1),
                    alignment: Alignment.center,
                    child: Text(
                      option.wordEnglish.isNotEmpty
                          ? option.wordEnglish[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontSize: 64,
                        color: Color(0xFF78909C),
                      ),
                    ),
                  ),
                ),
                if (state == _OptionState.correct ||
                    state == _OptionState.wrong)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: state == _OptionState.correct
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFC62828),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        state == _OptionState.correct ? '✓' : '✕',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!shake) return tile;
    return AnimatedBuilder(
      animation: shakeController,
      builder: (context, child) {
        final offset = math.sin(shakeController.value * math.pi * 4) * 6;
        return Transform.translate(offset: Offset(offset, 0), child: child);
      },
      child: tile,
    );
  }
}

// Quiz prev/next button (Ali, 28 Dec 2026): 15px taller than
// before (76 -> 91), slightly darker than the old solid
// AppColors.loadingStart (0xFF0B307B -> 0xFF08245E) at half
// opacity at rest, visibly more opaque while pressed, and a
// double-chevron icon instead of the plain arrow.
class _QuizNavButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _QuizNavButton({required this.icon, required this.onTap});

  @override
  State<_QuizNavButton> createState() => _QuizNavButtonState();
}

class _QuizNavButtonState extends State<_QuizNavButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    // Rest: half opacity. Pressed: more opaque. Disabled:
    // fainter still, so the first question's prev reads off.
    final opacity = !enabled ? 0.25 : (_pressed ? 0.85 : 0.5);
    return SizedBox(
      height: 91,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          borderRadius: BorderRadius.circular(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              color: const Color(0xFF08245E).withValues(alpha: opacity),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              widget.icon,
              size: 44,
              color: const Color(0xFFD5FBFE)
                  .withValues(alpha: enabled ? 1 : 0.6),
            ),
          ),
        ),
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final double size;

  const _SquareIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(4),
      elevation: 8,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}
