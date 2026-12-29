import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'app_logo.dart';
import 'fa_text.dart';

/// Full-page animated "Memorize Me" loading (Ali, 30 Dec
/// 2026), redesigned in the site theme — mint -> sky ->
/// teal — instead of the old navy gradient that did not
/// match the theme. The logo sits ABOVE the letter
/// animation and, once the icon has loaded, opens like a
/// square from the centre: width 0 -> ~80 logical px.
/// While this layer shows, no progress bar is shown with
/// it (see player_screen). Loading-first: this is the
/// first thing painted while provider.isLoading, and it
/// stays until the data is on page.
class LoadingLayer extends StatefulWidget {
  const LoadingLayer({super.key});

  @override
  State<LoadingLayer> createState() => _LoadingLayerState();
}

class _LoadingLayerState extends State<LoadingLayer>
    with TickerProviderStateMixin {
  static const _row1 = ['M', 'e', 'm', 'o', 'r', 'i', 'z', 'e'];
  static const _row2 = ['M', 'e', '!'];
  bool _logoLoaded = false;
  late final List<AnimationController> _controllers;
  late final List<Animation<double>> _opacities;
  late final List<Animation<Offset>> _offsets;

  @override
  void initState() {
    super.initState();
    final letters = [..._row1, ..._row2];
    _controllers = List.generate(letters.length, (i) {
      return AnimationController(
        vsync: this,
        duration: const Duration(seconds: 4),
      );
    });
    _opacities = [];
    _offsets = [];
    for (var i = 0; i < letters.length; i++) {
      final c = _controllers[i];
      _opacities.add(
        TweenSequence<double>([
          TweenSequenceItem(tween: ConstantTween(0), weight: 10),
          TweenSequenceItem(tween: Tween(begin: 0, end: 0.5), weight: 15),
          TweenSequenceItem(tween: ConstantTween(0.5), weight: 10),
          TweenSequenceItem(tween: Tween(begin: 0.5, end: 1), weight: 15),
          TweenSequenceItem(tween: ConstantTween(1), weight: 50),
        ]).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)),
      );
      _offsets.add(
        TweenSequence<Offset>([
          TweenSequenceItem(
            tween: ConstantTween(const Offset(0, 0.45)),
            weight: 10,
          ),
          TweenSequenceItem(
            tween: Tween(
              begin: const Offset(0, 0.45),
              end: const Offset(0, -0.12),
            ),
            weight: 15,
          ),
          TweenSequenceItem(
            tween: ConstantTween(const Offset(0, -0.12)),
            weight: 10,
          ),
          TweenSequenceItem(
            tween: Tween(begin: const Offset(0, -0.12), end: Offset.zero),
            weight: 15,
          ),
          TweenSequenceItem(tween: ConstantTween(Offset.zero), weight: 50),
        ]).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)),
      );
      Future.delayed(Duration(milliseconds: i * 100), () {
        if (mounted) _controllers[i].repeat();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  // Both rows navy (Ali, 30 Dec 2026): «Me!» is exactly the
  // same colour as «Memorize» — no green/teal accent on Me.
  Widget _row(
    List<String> letters,
    int offset, {
    Color color = AppColors.navy,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < letters.length; i++)
          FadeTransition(
            opacity: _opacities[offset + i],
            child: SlideTransition(
              position: _offsets[offset + i],
              child: FaText(
                letters[i],
                style: TextStyle(
                  // Web .loading-title is 4rem (64px).
                  fontSize: 64,
                  fontWeight: FontWeight.bold,
                  color: color,
                  height: 1.15,
                  shadows: const [
                    Shadow(color: Color(0x99FFFFFF), blurRadius: 20),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Logo above the animation: a square that opens from
  /// the centre, width 0 -> 80, once the icon has loaded.
  /// The 80px height is always reserved, so the letters
  /// below never jump while it opens.
  Widget _logo() {
    return SizedBox(
      height: 80,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        width: _logoLoaded ? 80 : 0,
        height: 80,
        child: ClipRect(
          child: OverflowBox(
            minWidth: 80,
            maxWidth: 80,
            minHeight: 80,
            maxHeight: 80,
            alignment: Alignment.center,
            child: AppLogo(
              size: 80,
              onLoaded: () {
                if (mounted && !_logoLoaded) {
                  setState(() => _logoLoaded = true);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        // Site theme (Ali, 30 Dec 2026): mint primary
        // #cfffeb -> sky secondary #86d4f8 -> teal
        // #3988b6, the same family as the lists wrapper
        // and notifications, replacing the old navy
        // loading gradient.
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            AppColors.secondary,
            AppColors.noticeTeal,
          ],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _logo(),
            const SizedBox(height: 20),
            _row(_row1, 0),
            _row(_row2, _row1.length, color: AppColors.navy),
          ],
        ),
      ),
    );
  }
}
