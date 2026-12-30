// Quiz screen, ported from the web
// (AliZok/Memorize, branch master: src/views/TestView.vue).
//
// Flow: setup (pick a scope AND a method) -> one question at a
// time -> result (score ring, motivational message, retry /
// new quiz / playlist from wrong answers). Two methods (Ali,
// 28 Dec 2026): picture (English word, pick the right picture
// from 4) and dictation (the picture is shown, blank slots for
// every letter, type the word; a correct letter in its exact
// place gets a green underline under it).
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
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../models/phrase.dart';
import '../providers/app_provider.dart';
import '../services/crowd_cheer_sound.dart';
import '../services/meanings_service.dart';
import '../services/quiz_history_service.dart';
import '../services/quiz_progress_service.dart';
import '../theme/app_colors.dart';
import '../widgets/hover_select.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/page_title.dart';
import '../providers/auth_provider.dart';
import '../services/language_service.dart';
import '../widgets/submit_button.dart';
import '../utils/quiz_logic.dart';
import '../widgets/fa_text.dart';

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

enum _QuizMethod { picture, dictation }

class QuizScreen extends StatefulWidget {
  /// Bottom-nav taps other than Quiz: pop back to the player,
  /// which opens that destination (Ali, 24 Dec 2026).
  final ValueChanged<int>? onNavigate;

  const QuizScreen({super.key, this.onNavigate});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> with TickerProviderStateMixin {
  _QuizPhase _phase = _QuizPhase.setup;
  // Method picked on the setup page (Ali, 28 Dec 2026):
  // picture (the original) or dictation (type the word).
  _QuizMethod _method = _QuizMethod.picture;
  // Dictation: typed letters per question, kept so going
  // prev/next shows the typed state preserved.
  List<String> _dictationInputs = [];
  final TextEditingController _dictationController = TextEditingController();
  final FocusNode _dictationFocus = FocusNode();
  bool _syncingDictation = false;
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
  // Perfect-score confetti (Ali, 28 Dec 2026).
  late final AnimationController _confettiController;
  // Flip the answered picture to the word's specs back
  // (Ali, 28 Dec 2026), both methods.
  late final AnimationController _flipController;
  bool _flipped = false;
  bool _historyRecorded = false;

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
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    );
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    // Parse meanings ahead of the first flip, like the card.
    MeaningsService.instance.load();
    _refreshSetupInfo();
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _shakeController.dispose();
    _confettiController.dispose();
    _flipController.dispose();
    _dictationController.dispose();
    _dictationFocus.dispose();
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

  // Tap the picture after answering: flip to the word's
  // full specs, tap again flips back (Ali, 28 Dec 2026).
  // Never before answering, never during the silent reveal.
  void _toggleFlip() {
    if (_answers[_index] == null || _revealing) return;
    setState(() => _flipped = !_flipped);
    if (_flipped) {
      _flipController.forward();
    } else {
      _flipController.reverse();
    }
  }

  void _showQuestion(int i) {
    _flipped = false;
    _flipController.value = 0;
    setState(() {
      _index = i;
      final a = _answers[i];
      _feedback = a == null
          ? null
          : _Feedback(isCorrect: a.isCorrect, chosenPhraseId: a.chosenPhraseId);
    });
    final q = _currentQuestion;
    if (_method == _QuizMethod.dictation) {
      // Restore this question's typed letters into the hidden
      // input, and open the keyboard when it is still
      // unanswered so typing can start right away.
      _syncingDictation = true;
      _dictationController.text = i < _dictationInputs.length
          ? _dictationInputs[i]
          : '';
      _dictationController.selection = TextSelection.collapsed(
        offset: _dictationController.text.length,
      );
      _syncingDictation = false;
      if (_answers[i] == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _dictationFocus.requestFocus();
        });
      } else {
        _dictationFocus.unfocus();
      }
    }
    // The word itself, spoken once per question as it appears
    // — dictation included (Ali, 28 Dec 2026): hearing the
    // word is part of the dictation test. _playUrl stops any
    // previous audio first, so questions never overlap; the
    // speaker button replays it on demand.
    if (q != null) {
      unawaited(_playUrl(q.voiceUrl));
    }
  }

  // Letters of the word that get a blank slot, in order.
  // Spaces become a gap and hyphens/apostrophes are shown
  // prefilled, so only real letters are typed.
  static List<String> _dictationLetters(String word) =>
      word.split('').where((c) => RegExp(r'[A-Za-z]').hasMatch(c)).toList();

  // Tap on the blanks brings the keyboard back (Ali, 28 Dec
  // 2026). Dismissing the keyboard with the system back
  // button leaves the hidden field still focused, so a plain
  // requestFocus() is a no-op and nothing reopens; drop focus
  // first, then refocus next frame and explicitly ask the
  // platform to show the keyboard again.
  void _reopenDictationKeyboard() {
    _dictationController.selection = TextSelection.collapsed(
      offset: _dictationController.text.length,
    );
    _dictationFocus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dictationFocus.requestFocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  Future<void> _onDictationChanged(String value) async {
    if (_syncingDictation || _method != _QuizMethod.dictation) return;
    final q = _currentQuestion;
    if (q == null || _answers[_index] != null || _revealing) return;
    final letters = _dictationLetters(q.wordEnglish);
    // Keep letters only, never more than the word has.
    var typed = value.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (typed.length > letters.length) {
      typed = typed.substring(0, letters.length);
    }
    if (typed != value) {
      _syncingDictation = true;
      _dictationController.text = typed;
      _dictationController.selection = TextSelection.collapsed(
        offset: typed.length,
      );
      _syncingDictation = false;
    }
    setState(() => _dictationInputs[_index] = typed);
    final complete =
        typed.length == letters.length &&
        typed.toLowerCase() == letters.join().toLowerCase();
    if (!complete) return;
    // Full word correct: lock it in like a right picture
    // answer — feedback, SM-2, meaning voice. Next/swipe
    // then moves on (no forced auto-advance).
    setState(() {
      _feedback = const _Feedback(isCorrect: true, chosenPhraseId: null);
      _answers[_index] = _QuizAnswer(phraseId: q.phraseId, isCorrect: true);
    });
    _dictationFocus.unfocus();
    await QuizProgressService.recordAnswer(q.phraseId, true);
    await _playUrl(q.voiceSecondUrl ?? q.voiceUrl);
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
        _error = S(context.read<LanguageService>().isFa).needFourShort;
        _startingQuiz = false;
      });
      return;
    }
    _audioPlayer.stop();
    _confettiController.reset();
    _historyRecorded = false;
    setState(() {
      _quiz = buildQuiz(pool);
      _answers = List<_QuizAnswer?>.filled(_quiz.length, null);
      _dictationInputs = List<String>.filled(_quiz.length, '');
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

  bool get _isPerfect => _quiz.isNotEmpty && _correctCount == _quiz.length;

  String _scopeLabel() {
    final s = S.of(context);
    if (_scope == 'all') return s.allPhrases;
    if (_scope.startsWith('level:')) {
      return s.level(_scope.substring('level:'.length));
    }
    if (_scope.startsWith('playlist:')) {
      final id = int.tryParse(_scope.substring('playlist:'.length));
      for (final playlist in context.read<AppProvider>().playlists) {
        if (playlist.id == id) return s.playlistLabel(playlist.title);
      }
    }
    return _scope;
  }

  // Quiz completed (Ali, 28 Dec 2026): save it to the
  // on-device history for the profile chart, and celebrate
  // a perfect score with confetti + crowd cheering.
  void _finishQuiz() {
    setState(() => _phase = _QuizPhase.result);
    if (!_historyRecorded && _quiz.isNotEmpty) {
      _historyRecorded = true;
      unawaited(
        QuizHistoryService.record(
          QuizHistoryEntry(
            at: DateTime.now(),
            score: _score,
            correct: _correctCount,
            total: _quiz.length,
            percent: _correctPercent,
            method: _method == _QuizMethod.dictation ? 'dictation' : 'picture',
            scope: _scopeLabel(),
          ),
        ),
      );
    }
    if (_isPerfect) {
      _confettiController.forward(from: 0);
      unawaited(_playCrowdCheer());
    }
  }

  // Real recorded football crowd goal cheer (CC0, see
  // CrowdCheerSound) — perfect score only.
  Future<void> _playCrowdCheer() async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.setFilePath(await CrowdCheerSound.filePath());
      await _audioPlayer.play();
    } catch (_) {
      // Celebration sound is a bonus; the result still shows.
    }
  }

  // Advance after a reveal pause, to the next question (or
  // the result on the last one) / back to the previous one.
  void _advanceAfterReveal(int dir) {
    if (!mounted) return;
    setState(() => _revealing = false);
    _audioPlayer.stop();
    if (dir > 0) {
      if (_isLast) {
        _finishQuiz();
      } else {
        _showQuestion(_index + 1);
      }
    } else {
      _showQuestion(_index - 1);
    }
  }

  // Leaving a question unanswered: first reveal the correct answer,
  // then take the negative mark and move on. Going NEXT the
  // reveal is silent and quick (Ali, 28 Dec 2026): no word or
  // meaning voice, correct answer shown ~800ms, then advance
  // (the next question then speaks its own word as usual).
  Future<void> _skipAndGo(int dir, {bool silentReveal = false}) async {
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
      if (_method == _QuizMethod.dictation) {
        // Reveal the correct spelling in the slots during the
        // pause, like the correct tile lights up in picture
        // mode.
        _dictationInputs[_index] = _dictationLetters(q.wordEnglish).join();
        _syncingDictation = true;
        _dictationController.text = _dictationInputs[_index];
        _syncingDictation = false;
      }
    });
    _dictationFocus.unfocus();
    await QuizProgressService.recordAnswer(q.phraseId, false);
    if (silentReveal) {
      // No audio at all during the next-reveal: stop whatever
      // is playing and just show the correct answer briefly.
      await _audioPlayer.stop();
      _revealTimer = Timer(
        const Duration(milliseconds: 800),
        () => _advanceAfterReveal(dir),
      );
    } else {
      await _playUrl(q.voiceSecondUrl ?? q.voiceUrl);
      _revealTimer = Timer(
        const Duration(seconds: 1),
        () => _advanceAfterReveal(dir),
      );
    }
  }

  void _goNext() {
    if (_revealing) return;
    if (_feedback == null) {
      unawaited(_skipAndGo(1, silentReveal: true));
      return;
    }
    // Already answered: the correct answer is already shown
    // (green tile / green spelling). Hold it silently for a
    // brief moment, then advance; _revealing blocks a second
    // tap from advancing twice.
    setState(() => _revealing = true);
    _audioPlayer.stop();
    _revealTimer = Timer(
      const Duration(milliseconds: 800),
      () => _advanceAfterReveal(1),
    );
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
      final title = S(context.read<LanguageService>().isFa).quizMistakesTitle(
        '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}',
      );
      final playlist = await provider.createNewPlaylist(title, null);
      await provider.addPhrasesToPlaylist(_wrongPhraseIds, playlist.id);
      if (!mounted) return;
      setState(() {
        _createdPlaylistTitle = title;
        _playlistCreated = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = S(
          context.read<LanguageService>().isFa,
        ).couldNotCreatePlaylistRetry,
      );
    } finally {
      if (mounted) setState(() => _creatingPlaylist = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    return Scaffold(
      // Quiz page colours (Ali, 30 Dec 2026, web parity):
      // mint #cfffeb -> sky #e8f7ff -> white, distinct from
      // the profile turquoise/sky. Painted as a gradient
      // behind the body below; scaffold stays white.
      backgroundColor: Colors.white,
      // Start Quiz is NOT pinned/floating here any more
      // (Ali, 30 Dec 2026): it sits static at the bottom of
      // the setup page content, same width as the cards and
      // other items, and scrolls with the page.
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0, 0.45, 1],
            colors: [Color(0xFFCFFFEB), Color(0xFFE8F7FF), Colors.white],
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _navVisible = !_navVisible),
          child: SafeArea(
            bottom: true,
            child: Column(
              children: [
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
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                PageTitle(s.quiz, color: AppColors.loadingStart),
                const SizedBox(height: 20),
                // One short line only (Ali, 30 Dec 2026): no
                // قدم ۱/۲, no intro/excess explanations.
                // Standard arrangement below: scope dropdown,
                // method tiles, static start at page bottom.
                FaText(
                  s.chooseQuizScope,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.loadingStart,
                  ),
                ),
                const SizedBox(height: 14),
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDECEA),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: FaText(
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
                        label: s.level(s.noneLevel),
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
                const SizedBox(height: 20),
                // Method selector (Ali, 28 Dec 2026): pick the
                // list above, then picture or dictation here.
                Row(
                  children: [
                    Expanded(
                      child: _MethodTile(
                        icon: Icons.image_outlined,
                        label: s.pictureQuiz,
                        selected: _method == _QuizMethod.picture,
                        onTap: () =>
                            setState(() => _method = _QuizMethod.picture),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MethodTile(
                        icon: Icons.spellcheck,
                        label: s.dictationQuiz,
                        selected: _method == _QuizMethod.dictation,
                        onTap: () =>
                            setState(() => _method = _QuizMethod.dictation),
                      ),
                    ),
                  ],
                ),
                // Static start button at the page bottom (Ali,
                // 30 Dec 2026): in the page flow, not floating
                // or pinned; the Spacer only fills leftover
                // height on tall screens, and on short screens
                // the button scrolls with the content. Width =
                // the setup column width, exactly like the
                // dropdown and method cards above it.
                const Spacer(),
                const SizedBox(height: 28),
                SubmitButton(
                  onPressed: _loadingSetup || _poolWithPicture < minPool
                      ? null
                      : _startQuiz,
                  loading: _startingQuiz,
                  child: FaText(s.startQuiz),
                ),
                const SizedBox(height: 12),
              ],
            ),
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
      // Prev/next sit LEFT and RIGHT beside the pictures
      // (Ali, 31 Dec 2026), like the learning page arrows:
      // 64 wide on roomy screens (the learning-page size),
      // narrower on small screens but never under a usable
      // 48 tap width, tall so the tap target stays large.
      // The picture area takes whatever width remains, so
      // nothing overflows at any screen size.
      child: LayoutBuilder(
        builder: (context, stageConstraints) {
          final navWidth = stageConstraints.maxWidth >= 520 ? 64.0 : 48.0;
          final navGap = stageConstraints.maxWidth >= 520 ? 12.0 : 6.0;
          final navHeight = math.min(128.0, stageConstraints.maxHeight);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _QuizNavButton(
                icon: Icons.keyboard_double_arrow_left,
                width: navWidth,
                height: navHeight,
                onTap: _index == 0 || _revealing ? null : _goPrev,
              ),
              SizedBox(width: navGap),
              Expanded(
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
                        FaText(
                          '${_index + 1} / ${_quiz.length}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.loadingStart,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_method == _QuizMethod.dictation)
                      Expanded(child: _buildDictationStage(q))
                    else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 4,
                        ),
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
                        child: FaText(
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
                        // Square picture options (Ali, 31 Dec 2026),
                        // no longer rectangular: each tile is sized
                        // from BOTH the available width and height,
                        // so the 2x2 of squares always fits whole
                        // beside the side arrows, centred, with no
                        // overflow or clipped row on short screens.
                        child: LayoutBuilder(
                          builder: (context, gridConstraints) {
                            final tile = math.max(
                              0.0,
                              math.min(
                                (gridConstraints.maxWidth - 12) / 2,
                                (gridConstraints.maxHeight - 12) / 2,
                              ),
                            );
                            return Center(
                              child: SizedBox(
                                width: tile * 2 + 12,
                                height: tile * 2 + 12,
                                child: GridView.builder(
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 2,
                                        crossAxisSpacing: 12,
                                        mainAxisSpacing: 12,
                                        childAspectRatio: 1,
                                      ),
                                  itemCount: q.options.length,
                                  itemBuilder: (context, i) {
                                    final state = _optionState(q.options[i], q);
                                    return _QuizOptionTile(
                                      option: q.options[i],
                                      state: state,
                                      shake:
                                          _feedback != null &&
                                          !_feedback!.isCorrect &&
                                          _feedback!.chosenPhraseId ==
                                              q.options[i].phraseId,
                                      shakeController: _shakeController,
                                      // Before answering a tap selects; after
                                      // answering, tapping the correct picture
                                      // flips it to the word's specs (Ali,
                                      // 28 Dec 2026).
                                      onTap: state == _OptionState.idle
                                          ? () => _choose(q.options[i])
                                          : state == _OptionState.correct &&
                                                !_revealing
                                          ? _toggleFlip
                                          : null,
                                      flipController: _flipController,
                                      back: _buildWordBack(
                                        q,
                                        radius: 4,
                                        compact: true,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: navGap),
              _QuizNavButton(
                icon: Icons.keyboard_double_arrow_right,
                width: navWidth,
                height: navHeight,
                onTap: _revealing ? null : _goNext,
              ),
            ],
          );
        },
      ),
    );
  }

  // Dictation question (Ali, 28 Dec 2026): the word's picture
  // big and clear, a speaker button to hear it, then one
  // blank slot per letter. Typing fills the slots letter by
  // letter (real keyboard, backspace works); a letter that is
  // correct in its exact place gets a green underline under
  // it right away, a wrong one a soft red underline. Spaces
  // are a gap, hyphens/apostrophes come prefilled.
  Widget _buildDictationStage(QuizQuestion q) {
    final s = S.of(context);
    final typed = _index < _dictationInputs.length
        ? _dictationInputs[_index]
        : '';
    final correctImage = q.options
        .firstWhere(
          (o) => o.phraseId == q.phraseId,
          orElse: () => q.options.first,
        )
        .imageUrl;
    final answered = _answers[_index] != null;
    // Theme green for the correct-letter underline: the
    // site accent lime deepened enough to read on white.
    const correctGreen = Color(0xFF7CB342);
    var letterPos = 0;
    final slots = <Widget>[];
    for (final ch in q.wordEnglish.split('')) {
      if (ch == ' ') {
        slots.add(const SizedBox(width: 18));
        continue;
      }
      if (!RegExp(r'[A-Za-z]').hasMatch(ch)) {
        slots.add(
          SizedBox(
            width: 16,
            child: FaText(
              ch,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: AppColors.loadingStart,
              ),
            ),
          ),
        );
        continue;
      }
      final pos = letterPos++;
      final hasLetter = pos < typed.length;
      final isRight = hasLetter && typed[pos].toLowerCase() == ch.toLowerCase();
      // No square per letter (Ali, 28 Dec 2026): the letter
      // sits above one solid continuous underline (never
      // dashes — Ali, 28 Dec 2026); a correct letter turns
      // it green, a wrong one soft red, an empty place
      // stays sky.
      slots.add(
        SizedBox(
          width: 30,
          height: 56,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              FaText(
                hasLetter ? typed[pos].toLowerCase() : '',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: isRight ? correctGreen : AppColors.loadingStart,
                ),
              ),
              const SizedBox(height: 4),
              _LetterLine(
                color: !hasLetter
                    ? const Color(0xFF86D4F8)
                    : isRight
                    ? correctGreen
                    : const Color(0xFFFF8A80),
                thick: hasLetter,
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        // Every dictation picture in exactly the same square
        // frame (Ali, 28 Dec 2026): AspectRatio fixes the
        // frame size question to question, cover fills it
        // without deforming the image.
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              // Rounded from the very first frame (Ali, 28 Dec
              // 2026): the frame itself clips anti-aliased with
              // radius 16, placeholder/error carry the same
              // radius, and fade-in is zero so corners never
              // show sharp first and round afterwards.
              // After completion/reveal, tapping the picture
              // flips it to the word's specs (Ali, 28 Dec
              // 2026); before that, no flip.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: answered && !_revealing ? _toggleFlip : null,
                child: _FlipCard(
                  controller: _flipController,
                  front: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECEFF1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: CachedNetworkImage(
                      imageUrl: correctImage,
                      fit: BoxFit.cover,
                      fadeInDuration: Duration.zero,
                      fadeOutDuration: Duration.zero,
                      placeholder: (_, __) => Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFECEFF1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      imageBuilder: (_, imageProvider) => ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image(image: imageProvider, fit: BoxFit.cover),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFECEFF1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.image_outlined,
                          size: 72,
                          color: Color(0xFF78909C),
                        ),
                      ),
                    ),
                  ),
                  back: _buildWordBack(q, radius: 16),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SquareIconButton(
              icon: Icons.volume_up,
              color: const Color(0x38424242),
              size: 56,
              onTap: () => _playUrl(q.voiceUrl),
            ),
            if (_feedback != null) ...[
              const SizedBox(width: 16),
              FaText(
                _feedback!.isCorrect ? '✓' : '✕',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: _feedback!.isCorrect
                      ? correctGreen
                      : const Color(0xFFC62828),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (!answered)
          FaText(
            s.dictationHint,
            textAlign: s.align,
            style: const TextStyle(color: AppColors.loadingStart, fontSize: 15),
          ),
        const SizedBox(height: 6),
        // Tap the slots to (re)open the keyboard; the hidden
        // field behind them does the actual typing.
        // One overall word area (Ali, 28 Dec 2026): a single
        // white card holding the solid-underlined letter
        // places, tap it to (re)open the keyboard.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: answered ? null : _reopenDictationKeyboard,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD6F0FD)),
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: slots,
            ),
          ),
        ),
        // Invisible real input: keyboard, backspace and
        // letter-by-letter filling all come from here.
        SizedBox(
          height: 1,
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: _dictationController,
              focusNode: _dictationFocus,
              enabled: !answered,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _onDictationChanged,
            ),
          ),
        ),
      ],
    );
  }

  // Back of the flipped picture (Ali, 28 Dec 2026): all the
  // word's specs, same data as the phrase card back — word,
  // Persian meaning, level, category, type.
  Widget _buildWordBack(
    QuizQuestion q, {
    required double radius,
    bool compact = false,
  }) {
    var categoryTitle = '';
    if (q.categoryId != null) {
      for (final c in context.read<AppProvider>().categories) {
        if (c.id == q.categoryId) {
          categoryTitle = c.title;
          break;
        }
      }
    }
    final level = q.level == 'none' ? S.of(context).noneLevel : q.level;
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.secondary],
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 8 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _SpecBadge(
                  text: level,
                  background: AppColors.text2,
                  foreground: AppColors.primary,
                  compact: compact,
                ),
                _SpecBadge(
                  text: q.mainCategoryId == 2
                      ? S.of(context).sentence
                      : S.of(context).phrase,
                  background: AppColors.arrow,
                  foreground: AppColors.navy,
                  compact: compact,
                ),
              ],
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: FaText(
                      q.wordEnglish,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: compact ? 19 : 30,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ),
                  SizedBox(height: compact ? 4 : 10),
                  Flexible(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: MeaningsService.instance.loadedNotifier,
                      builder: (context, loaded, _) {
                        final meaning = MeaningsService.instance.meaningFor(
                          q.wordEnglish,
                        );
                        final text =
                            meaning ??
                            (loaded
                                ? S.of(context).meaningNotRegistered
                                : S.of(context).loadingMeaning);
                        return FaText(
                          text,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.text2,
                            fontSize: meaning != null
                                ? (compact ? 17 : 24)
                                : 13,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        );
                      },
                    ),
                  ),
                  if (categoryTitle.isNotEmpty) ...[
                    SizedBox(height: compact ? 6 : 12),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x8CFFFFFF),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.category_outlined,
                              size: compact ? 13 : 16,
                              color: AppColors.text2,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: FaText(
                                categoryTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.text2,
                                  fontSize: compact ? 12 : 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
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
    // Perfect score (Ali, 28 Dec 2026): confetti cannons
    // burst over the result in three waves for ~4.5s,
    // never blocking the buttons.
    return Stack(
      children: [
        _buildResultContent(),
        if (_isPerfect)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confettiController,
                builder: (context, _) => CustomPaint(
                  painter: _ConfettiPainter(_confettiController.value),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildResultContent() {
    final s = S.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isPerfect) ...[
                FaText(
                  s.perfectScore,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF2E7D32),
                  ),
                ),
                const SizedBox(height: 16),
              ],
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
                    FaText(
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
              FaText(
                s.correctOf(_correctCount, _quiz.length),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.loadingStart,
                ),
              ),
              FaText(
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
                  child: FaText(
                    s.negative(_skippedCount),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFC62828),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              FaText(
                s.motivational((_correctPercent / 10).floor()),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.loadingStart,
                  fontSize: 15,
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FaText(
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
                        _audioPlayer.stop();
                        _confettiController.reset();
                        setState(() {
                          _phase = _QuizPhase.setup;
                          _quiz = [];
                          _answers = [];
                          _dictationInputs = [];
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
                  child: FaText(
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

// One half of the setup method selector (Ali, 28 Dec 2026):
// picture or dictation, selected tile in the submit-button
// light blue with a navy border.
class _MethodTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 84,
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF8ADAF0)
                : Colors.white.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? AppColors.loadingStart
                  : const Color(0xFFB9CBD8),
              width: selected ? 2.5 : 1.5,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: AppColors.loadingStart),
              const SizedBox(height: 6),
              FaText(
                label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.loadingStart,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizOptionTile extends StatelessWidget {
  final QuizOption option;
  final _OptionState state;
  final bool shake;
  final AnimationController shakeController;
  final VoidCallback? onTap;
  // After answering, the correct tile flips to the word's
  // specs back on tap (Ali, 28 Dec 2026).
  final AnimationController flipController;
  final Widget back;

  const _QuizOptionTile({
    required this.option,
    required this.state,
    required this.shake,
    required this.shakeController,
    required this.onTap,
    required this.flipController,
    required this.back,
  });

  @override
  Widget build(BuildContext context) {
    // No frame around options in the normal state (Ali,
    // 28 Dec 2026): the border only appears with correct /
    // wrong feedback. Correct = site theme teal #14B8A6,
    // wrong = modern coral red #FF5A5F. Idle/dimmed keep a
    // transparent border of the same width so nothing jumps.
    final borderColor = switch (state) {
      _OptionState.correct => const Color(0xFF14B8A6),
      _OptionState.wrong => const Color(0xFFFF5A5F),
      _ => Colors.transparent,
    };
    final tile = Opacity(
      opacity: state == _OptionState.dimmed ? 0.3 : 1,
      child: GestureDetector(
        onTap: onTap,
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
                  color: const Color(0xFF14B8A6).withValues(alpha: 0.4),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
              if (state == _OptionState.wrong)
                BoxShadow(
                  color: const Color(0xFFFF5A5F).withValues(alpha: 0.4),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: _FlipCard(
              controller: flipController,
              // Only the correct tile ever flips; others stay
              // on their picture.
              enabled: state == _OptionState.correct,
              back: back,
              front: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: option.imageUrl,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      color: const Color(0xFFECEFF1),
                      alignment: Alignment.center,
                      child: FaText(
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
                              ? const Color(0xFF14B8A6)
                              : const Color(0xFFFF5A5F),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: FaText(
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

// Quiz prev/next button (Ali, 28 Dec 2026): slightly darker
// than the old solid AppColors.loadingStart (0xFF0B307B ->
// 0xFF08245E) at half opacity at rest, visibly more opaque
// while pressed, and a double-chevron icon instead of the
// plain arrow. Since 31 Dec 2026 it stands LEFT/RIGHT beside
// the pictures (64 wide on roomy screens like the learning
// page arrows, 48 on small screens, tall for a large tap
// target) instead of the old wide bottom row.
class _QuizNavButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double width;
  final double height;

  const _QuizNavButton({
    required this.icon,
    required this.onTap,
    required this.width,
    required this.height,
  });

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
      width: widget.width,
      height: widget.height,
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
              color: const Color(
                0xFFD5FBFE,
              ).withValues(alpha: enabled ? 1 : 0.6),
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

// Perfect-score confetti cannons (Ali, 28 Dec 2026): plain
// falling rectangles were too silly — now two side cannons
// burst inward/up plus a center burst, in 3 waves, 420
// pieces: fluttering ribbons, circles, stars and rounded
// rectangles in theme mint/sky/lime/navy + gold/pink.
// Real little physics: launch velocity, gravity, air sway,
// spin, fade at the end of each piece's life. Deterministic
// precomputed pieces, one CustomPaint — smooth, no jank,
// overlay only, touches pass through.
class _ConfettiPiece {
  final int cannon; // 0 left, 1 right, 2 center
  final double delay; // seconds
  final double vx; // screen-widths per second
  final double vy; // screen-heights per second (up negative)
  final double size;
  final double spin;
  final double phase;
  final int shape; // 0 ribbon, 1 circle, 2 star, 3 rounded rect
  final int colorIndex;
  const _ConfettiPiece(
    this.cannon,
    this.delay,
    this.vx,
    this.vy,
    this.size,
    this.spin,
    this.phase,
    this.shape,
    this.colorIndex,
  );
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  const _ConfettiPainter(this.t);

  static const _duration = 4.5; // seconds, matches controller
  static const _colors = [
    Color(0xFF6CD4E7), // sky
    Color(0xFF14B8A6), // mint teal
    Color(0xFFCDDC39), // lime
    Color(0xFF86D4F8), // light sky
    Color(0xFF123A63), // navy
    Color(0xFFF5C518), // gold
    Color(0xFFEC55A5), // pink
    Color(0xFF7CB342), // green
  ];

  static final List<_ConfettiPiece> _pieces = _buildPieces();

  static List<_ConfettiPiece> _buildPieces() {
    final random = math.Random(20261228);
    final pieces = <_ConfettiPiece>[];
    // 3 waves x (55 left + 55 right + 30 center) = 420.
    for (var wave = 0; wave < 3; wave++) {
      final waveDelay = wave * 0.85;
      for (var cannon = 0; cannon < 3; cannon++) {
        final count = cannon == 2 ? 30 : 55;
        for (var i = 0; i < count; i++) {
          final spread = random.nextDouble();
          final double vx;
          final double vy;
          if (cannon == 0) {
            // Left cannon: up and inward to the right.
            vx = 0.25 + spread * 0.75;
            vy = -(0.95 + random.nextDouble() * 0.55);
          } else if (cannon == 1) {
            // Right cannon: up and inward to the left.
            vx = -(0.25 + spread * 0.75);
            vy = -(0.95 + random.nextDouble() * 0.55);
          } else {
            // Center burst: every direction, mostly up.
            final angle = random.nextDouble() * math.pi * 2;
            final speed = 0.35 + random.nextDouble() * 0.55;
            vx = math.cos(angle) * speed;
            vy = math.sin(angle) * speed - 0.55;
          }
          pieces.add(
            _ConfettiPiece(
              cannon,
              waveDelay + random.nextDouble() * 0.12,
              vx,
              vy,
              6 + random.nextDouble() * 8,
              (random.nextDouble() - 0.5) * 14,
              random.nextDouble() * math.pi * 2,
              i % 4,
              random.nextInt(_colors.length),
            ),
          );
        }
      }
    }
    return pieces;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final now = t * _duration;
    const gravity = 0.62; // screen-heights per second^2
    const life = 3.1; // seconds per piece
    final paint = Paint();
    for (final piece in _pieces) {
      final dt = now - piece.delay;
      if (dt <= 0 || dt > life) continue;
      final origin = switch (piece.cannon) {
        0 => Offset(-10, size.height * 0.92),
        1 => Offset(size.width + 10, size.height * 0.92),
        _ => Offset(size.width / 2, size.height * 0.38),
      };
      // Air drag eases the launch, gravity pulls it down,
      // sway makes it flutter side to side as it falls.
      final drag = 1 - math.exp(-dt * 1.4);
      final x =
          origin.dx +
          piece.vx * size.width * drag / 1.4 +
          math.sin(dt * 5 + piece.phase) * 14;
      final y =
          origin.dy +
          piece.vy * size.height * dt +
          0.5 * gravity * size.height * dt * dt;
      if (y > size.height + 30) continue;
      final fade = dt > life - 0.6 ? (life - dt) / 0.6 : 1.0;
      paint.color = _colors[piece.colorIndex].withValues(
        alpha: fade.clamp(0.0, 1.0),
      );
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(piece.phase + piece.spin * dt);
      // Flutter: the piece flips around its own axis.
      final flip = math.cos(dt * 7 + piece.phase).abs();
      canvas.scale(0.25 + flip * 0.75, 1);
      final s = piece.size;
      switch (piece.shape) {
        case 0:
          // Ribbon: a wavy streamer strip.
          final path = Path()
            ..moveTo(-s * 0.35, -s * 1.4)
            ..quadraticBezierTo(s * 0.9, -s * 0.5, -s * 0.35, s * 0.4)
            ..quadraticBezierTo(s * 0.9, s * 1.1, -s * 0.35, s * 1.9)
            ..lineTo(s * 0.35, s * 1.9)
            ..quadraticBezierTo(s * 1.6, s * 1.1, s * 0.35, s * 0.4)
            ..quadraticBezierTo(s * 1.6, -s * 0.5, s * 0.35, -s * 1.4)
            ..close();
          canvas.drawPath(path, paint);
        case 1:
          canvas.drawCircle(Offset.zero, s * 0.55, paint);
        case 2:
          // Five-point star.
          final path = Path();
          for (var k = 0; k < 10; k++) {
            final radius = k.isEven ? s * 0.95 : s * 0.42;
            final angle = -math.pi / 2 + k * math.pi / 5;
            final point = Offset(
              math.cos(angle) * radius,
              math.sin(angle) * radius,
            );
            if (k == 0) {
              path.moveTo(point.dx, point.dy);
            } else {
              path.lineTo(point.dx, point.dy);
            }
          }
          path.close();
          canvas.drawPath(path, paint);
        default:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: s, height: s * 1.5),
              Radius.circular(s * 0.3),
            ),
            paint,
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

// One solid continuous underline under a dictation letter
// place (Ali, 28 Dec 2026): a single unbroken line, never
// dashes; slightly thicker once a letter is typed.
class _LetterLine extends StatelessWidget {
  final Color color;
  final bool thick;
  const _LetterLine({required this.color, required this.thick});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 26,
      height: 4,
      child: CustomPaint(painter: _LetterLinePainter(color, thick)),
    );
  }
}

class _LetterLinePainter extends CustomPainter {
  final Color color;
  final bool thick;
  const _LetterLinePainter(this.color, this.thick);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thick ? 4 : 3
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    // One solid line from end to end — no dashes.
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
  }

  @override
  bool shouldRepaint(_LetterLinePainter old) =>
      old.color != color || old.thick != thick;
}

// 3D flip between a picture front and the word-specs back,
// same rotationY as the phrase card (Ali, 28 Dec 2026). The
// back is pre-rotated so it lands upright, never mirrored.
class _FlipCard extends StatelessWidget {
  final AnimationController controller;
  final Widget front;
  final Widget back;
  // Tiles that never flip pass enabled:false and stay front
  // even while the shared controller animates the correct one.
  final bool enabled;

  const _FlipCard({
    required this.controller,
    required this.front,
    required this.back,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) return front;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final t = controller.value;
        final showBack = t >= 0.5;
        final angle = showBack ? (t - 1) * math.pi : t * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle),
          child: showBack ? back : front,
        );
      },
    );
  }
}

// Small level/type badge on the flip back, like the card back.
class _SpecBadge extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;
  final bool compact;

  const _SpecBadge({
    required this.text,
    required this.background,
    required this.foreground,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: FaText(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: compact ? 12 : 15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
