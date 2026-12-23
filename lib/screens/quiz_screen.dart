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
  const QuizScreen({super.key});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen>
    with SingleTickerProviderStateMixin {
  _QuizPhase _phase = _QuizPhase.setup;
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
  int _dueCount = 0;
  int _streak = 0;

  bool _creatingPlaylist = false;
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
      return provider.phrases
          .where((p) => p.normalizedLevel == level)
          .toList();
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
    final due = await QuizProgressService.getDueCount(
      pool.map((p) => p.id).toList(),
    );
    final streak = await QuizProgressService.getStreak();
    if (!mounted) return;
    setState(() {
      _poolWithPicture = countWithPicture(pool);
      _dueCount = due;
      _streak = streak;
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
    setState(() => _error = null);
    final provider = context.read<AppProvider>();
    final pool = _scopePool(provider);
    if (countWithPicture(pool) < minPool) {
      setState(() => _error = 'At least 4 phrases with pictures are needed.');
      return;
    }
    setState(() {
      _quiz = buildQuiz(pool);
      _answers = List<_QuizAnswer?>.filled(_quiz.length, null);
      _playlistCreated = false;
      _createdPlaylistTitle = '';
      _phase = _QuizPhase.quiz;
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
    _streak = await QuizProgressService.getStreak();
    if (mounted) setState(() {});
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
    _streak = await QuizProgressService.getStreak();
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

  void _close() {
    _audioPlayer.stop();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    return Scaffold(
      backgroundColor: AppColors.secondary,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Quiz',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.loadingStart,
                      ),
                    ),
                  ),
                  _SquareIconButton(
                    icon: Icons.close,
                    color: AppColors.closePink,
                    onTap: _close,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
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
    );
  }

  Widget _buildSetup(AppProvider provider) {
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
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Quiz',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: AppColors.loadingStart,
          ),
        ),
        const Text(
          'Which picture is this word?',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.loadingStart, fontSize: 15),
        ),
        const SizedBox(height: 24),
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
        DropdownButtonFormField<String>(
          initialValue: _scope,
          // Site theme (web): mint primary field on the sky
          // background, navy text, teal border/icon.
          dropdownColor: AppColors.primary,
          iconEnabledColor: AppColors.text2,
          style: const TextStyle(
            color: AppColors.loadingStart,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            labelText: 'Quiz scope',
            labelStyle: const TextStyle(color: AppColors.noticeTealDeep),
            filled: true,
            fillColor: AppColors.primary,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(7),
              borderSide: const BorderSide(color: AppColors.noticeTeal),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(7),
              borderSide: const BorderSide(
                color: AppColors.text2,
                width: 2,
              ),
            ),
          ),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(
                'All phrases (${_picturedCount(provider.phrases)})',
              ),
            ),
            for (final level in ['A1', 'A2', 'B1', 'B2', 'C1'])
              DropdownMenuItem(
                value: 'level:$level',
                child: Text(
                  'Level $level (${_picturedCount(provider.phrases.where((p) => p.normalizedLevel == level).toList())})',
                ),
              ),
            if (provider.canManage)
              DropdownMenuItem(
                value: 'level:none',
                child: Text(
                  'Level None (${_picturedCount(provider.phrases.where((p) => p.normalizedLevel == 'none').toList())})',
                ),
              ),
            const DropdownMenuItem(
              value: 'level:C2',
              enabled: false,
              child: Text('Level C2 — Coming soon'),
            ),
            ...provider.playlists.map(
              (p) => DropdownMenuItem(
                value: 'playlist:${p.id}',
                child: Text(
                  'Playlist: ${p.title} (${_picturedCount(provider.phrasesForPlaylist(p.id))})',
                ),
              ),
            ),
          ],
          onChanged: (v) {
            if (v == null) return;
            // Loading first, then the data work.
            setState(() {
              _loadingSetup = true;
              _scope = v;
            });
            _refreshSetupInfo();
          },
        ),
        const SizedBox(height: 12),
        if (_loadingSetup) ...[
          const LinearProgressIndicator(
            color: AppColors.loadingStart,
            backgroundColor: AppColors.primary,
            minHeight: 10,
          ),
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: AppColors.loadingStart,
                  strokeWidth: 3,
                ),
              ),
              SizedBox(width: 10),
              Text(
                'Loading quiz…',
                style: TextStyle(color: AppColors.loadingStart),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (!_loadingSetup)
          Text(
            '$_poolWithPicture phrases with pictures in this scope.'
            '${_dueCount > 0 ? ' $_dueCount due for review.' : ''}'
            '${_streak > 0 ? ' Your daily streak: $_streak days.' : ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.loadingStart),
          ),
        if (!_loadingSetup && _poolWithPicture < minPool)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'At least 4 phrases with pictures are needed to start a quiz.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFC62828),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          height: 80,
          child: ElevatedButton(
            onPressed: _loadingSetup || _poolWithPicture < minPool
                ? null
                : _startQuiz,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.loadingStart,
              foregroundColor: const Color(0xFFD5FBFE),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: const Text(
              'Start Quiz',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuizStage() {
    final q = _currentQuestion;
    if (q == null) return const SizedBox.shrink();
    return Column(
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
            const SizedBox(width: 12),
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
              child: SizedBox(
                height: 76,
                child: ElevatedButton(
                  onPressed: _index == 0 || _revealing ? null : _goPrev,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.loadingStart,
                    foregroundColor: const Color(0xFFD5FBFE),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: const Icon(Icons.arrow_back, size: 36),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 76,
                child: ElevatedButton(
                  onPressed: _revealing ? null : _goNext,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.loadingStart,
                    foregroundColor: const Color(0xFFD5FBFE),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: const Icon(Icons.arrow_forward, size: 36),
                ),
              ),
            ),
          ],
        ),
      ],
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
    return Column(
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
          '$_correctCount of ${_quiz.length} correct',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.loadingStart,
          ),
        ),
        Text(
          'Score: $_score',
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
              'Negative marks: $_skippedCount — you skipped $_skippedCount '
              'question${_skippedCount == 1 ? '' : 's'} unanswered.',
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
          style: const TextStyle(color: AppColors.loadingStart, fontSize: 15),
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
              child: SizedBox(
                height: 76,
                child: ElevatedButton(
                  onPressed: _startQuiz,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.loadingStart,
                    foregroundColor: const Color(0xFFD5FBFE),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: const Icon(Icons.refresh, size: 32),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 76,
                child: OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _phase = _QuizPhase.setup;
                      _quiz = [];
                      _answers = [];
                      _feedback = null;
                    });
                    _refreshSetupInfo();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.loadingStart,
                    side: const BorderSide(
                      color: Color(0x990B307B),
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: const Icon(Icons.add, size: 32),
                ),
              ),
            ),
            if (_wrongPhraseIds.isNotEmpty) ...[
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 76,
                  child: OutlinedButton(
                    onPressed: _creatingPlaylist || _playlistCreated
                        ? null
                        : _createWrongPlaylist,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.loadingStart,
                      side: const BorderSide(
                        color: Color(0x990B307B),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    child: _creatingPlaylist
                        ? const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          )
                        : const Icon(Icons.playlist_add, size: 32),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_playlistCreated)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              'Playlist "$_createdPlaylistTitle" created. Review it from the player screen.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF2E7D32),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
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
