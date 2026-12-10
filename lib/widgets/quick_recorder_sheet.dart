// Quick voice recorder, matching the web tray recorder
// (AliZok/Memorize, branch master: src/components/VoiceRecorder.vue).
//
// The web recorder starts recording the moment you tap the mic button
// and, when stopped, downloads the recording as an mp3. Here the sheet
// starts recording as soon as it opens; on stop you can preview the
// take, save it to the device, or use it straight as a phrase voice
// (the creator panel opens with the file pre-filled as V1).
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../theme/app_colors.dart';

class QuickRecorderSheet extends StatefulWidget {
  const QuickRecorderSheet({super.key});

  @override
  State<QuickRecorderSheet> createState() => _QuickRecorderSheetState();
}

class _QuickRecorderSheetState extends State<QuickRecorderSheet>
    with SingleTickerProviderStateMixin {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();
  late final AnimationController _pulseController;

  bool _isRecording = false;
  bool _hasPermission = true;
  bool _isPlayingPreview = false;
  File? _recordedFile;
  int _elapsedSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _previewPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlayingPreview =
            state.playing && state.processingState != ProcessingState.completed;
      });
    });
    _startRecording();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    // Never leave the native recorder running if the sheet goes away
    // mid-take: stop first, then dispose (record's dispose alone does
    // not stop an active recording).
    if (_isRecording) {
      unawaited(_recorder.stop());
    }
    _recorder.dispose();
    _previewPlayer.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    try {
      if (!await _recorder.hasPermission()) {
        if (!mounted) return;
        setState(() => _hasPermission = false);
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final path = '${tempDir.path}/quick_rec_$timestamp.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000),
        path: path,
      );
      if (!mounted) return;
      setState(() => _isRecording = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsedSeconds++);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _hasPermission = false);
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _recorder.stop();
      _timer?.cancel();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        if (path != null) _recordedFile = File(path);
      });
      if (path != null) {
        await _previewPlayer.setFilePath(path);
      }
    } catch (_) {
      if (mounted) setState(() => _isRecording = false);
    }
  }

  Future<void> _togglePreview() async {
    if (_isPlayingPreview) {
      await _previewPlayer.pause();
    } else {
      await _previewPlayer.seek(Duration.zero);
      await _previewPlayer.play();
    }
  }

  Future<void> _saveToDevice() async {
    final file = _recordedFile;
    if (file == null) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final saved =
          await file.copy('${dir.path}/recorded_audio_$timestamp.m4a');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved to ${saved.path}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the recording.')),
      );
    }
  }

  String get _elapsedLabel {
    final m = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    // No swipe-down/back dismiss while recording: the take must be
    // stopped first (the Stop button), otherwise the native recorder
    // would keep running after the sheet is gone.
    return PopScope(
      canPop: !_isRecording,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (!_hasPermission)
            const Text(
              'Microphone permission is needed to record.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFC62828), fontSize: 16),
            )
          else if (_isRecording) ...[
            FadeTransition(
              opacity: _pulseController,
              child: Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: Colors.redAccent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.mic, color: Colors.white, size: 44),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Recording... $_elapsedLabel',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.redAccent,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap stop when you are done',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _stopRecording,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text(
                  'Stop',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ] else if (_recordedFile != null) ...[
            const Icon(Icons.check_circle, color: Colors.green, size: 48),
            const SizedBox(height: 8),
            Text(
              'Recorded ($_elapsedLabel)',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: _togglePreview,
                      icon: Icon(_isPlayingPreview
                          ? Icons.pause
                          : Icons.play_arrow),
                      label: Text(
                          _isPlayingPreview ? 'Pause' : 'Preview'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.navy,
                        side: const BorderSide(color: AppColors.navy),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: _saveToDevice,
                      icon: const Icon(Icons.save_alt),
                      label: const Text('Save to device'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.navy,
                        side: const BorderSide(color: AppColors.navy),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(_recordedFile),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8ADAF0),
                  foregroundColor: const Color(0xFF374F96),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text(
                  'Use as phrase voice',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ] else
            const CircularProgressIndicator(),
        ],
      ),
      ),
    );
  }
}
