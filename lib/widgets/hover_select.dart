import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'loading_progress_bar.dart';
import 'fa_text.dart';

/// One option of [HoverSelect], mirroring the web HoverSelect
/// option shape: value + label, an optional yellow [note] at the
/// right end (counts, "Coming soon"), and [disabled].
class HoverSelectOption {
  final String value;
  final String label;
  final String note;
  final bool disabled;

  const HoverSelectOption({
    required this.value,
    required this.label,
    this.note = '',
    this.disabled = false,
  });
}

/// App port of the web HoverSelect (AliZok/Memorize branch `auth`,
/// src/components/HoverSelect.vue), as used by the web quiz scope
/// dropdown: 48px gradient trigger (#1173c6 -> #0b307b, mint text,
/// sky chevron that flips), and a dark blurred panel
/// (rgba(0,0,0,0.45), blur 10) sliding out from underneath it with
/// mint options, the selected one teal (rgba(108,212,231,0.26)
/// background, #6cd4e7 text, check icon), yellow notes, disabled
/// options dimmed and unselectable.
///
/// Behaviour, same as the web: tap toggles, tapping outside
/// closes, and choosing an option first shows the loading
/// progress bar on that option (panel pinned open) and lets it
/// paint, only then calls [onChanged]; the panel stays open while
/// the parent's [loading] runs (at least 250ms, the web quiz's
/// pending-min-ms) and closes when it ends.
class HoverSelect extends StatefulWidget {
  final List<HoverSelectOption> options;
  final String value;
  final bool loading;
  final ValueChanged<String> onChanged;
  final double height;

  /// Trigger gradient override (profile active level:
  /// teal -> sky, Ali 30 Dec 2026 web parity).
  final List<Color>? triggerColors;

  const HoverSelect({
    super.key,
    required this.options,
    required this.value,
    this.loading = false,
    required this.onChanged,
    this.height = 48,
    this.triggerColors,
  });

  @override
  State<HoverSelect> createState() => _HoverSelectState();
}

class _HoverSelectState extends State<HoverSelect> {
  bool _open = false;
  String? _pendingValue;
  DateTime? _pendingStartedAt;
  Timer? _closeTimer;

  static const _pendingMin = Duration(milliseconds: 250);

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(HoverSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Parent loading finished -> close after the minimum pending
    // time, like the web watcher on the `loading` prop.
    if (_pendingValue != null && oldWidget.loading && !widget.loading) {
      _scheduleClose();
    }
  }

  void _scheduleClose() {
    _closeTimer?.cancel();
    final started = _pendingStartedAt;
    final elapsed = started == null
        ? _pendingMin
        : DateTime.now().difference(started);
    final wait = elapsed >= _pendingMin ? Duration.zero : _pendingMin - elapsed;
    _closeTimer = Timer(wait, () {
      if (!mounted || widget.loading) return;
      setState(() {
        _open = false;
        _pendingValue = null;
        _pendingStartedAt = null;
      });
    });
  }

  Future<void> _select(HoverSelectOption option) async {
    if (option.disabled || _pendingValue != null) return;
    // Loading FIRST on the clicked option, panel pinned open, and
    // let it paint before the parent does any data work.
    setState(() {
      _pendingValue = option.value;
      _pendingStartedAt = DateTime.now();
      _open = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    widget.onChanged(option.value);
    // Same value re-chosen: the parent loading may never cycle, so
    // finish here (web fallback timer).
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || widget.loading || _pendingValue == null) return;
      setState(() {
        _open = false;
        _pendingValue = null;
        _pendingStartedAt = null;
      });
    });
  }

  String get _selectedLabel {
    for (final option in widget.options) {
      if (option.value == widget.value) return option.label;
    }
    return 'Select…';
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      onTapOutside: (_) {
        if (_pendingValue != null) return;
        if (_open) setState(() => _open = false);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTrigger(),
          ClipRect(
            child: AnimatedAlign(
              alignment: Alignment.topCenter,
              heightFactor: _open ? 1 : 0,
              duration: const Duration(milliseconds: 320),
              curve: const Cubic(0.22, 1, 0.36, 1),
              child: AnimatedOpacity(
                opacity: _open ? 1 : 0,
                duration: const Duration(milliseconds: 240),
                child: Transform.translate(
                  // Tucked 7px underneath the trigger, like the web
                  // panel's margin-top: -7px.
                  offset: const Offset(0, -7),
                  child: _buildPanel(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrigger() {
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              widget.triggerColors ??
              const [AppColors.text2, AppColors.loadingStart],
        ),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: AppColors.loadingStart.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: () {
            if (_pendingValue != null) return;
            setState(() => _open = !_open);
          },
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FaText(
                    _selectedLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: const Icon(
                    Icons.keyboard_arrow_down,
                    size: 20,
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanel() {
    return Container(
      margin: const EdgeInsets.only(top: 7),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(7)),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF06182B).withValues(alpha: 0.4),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(7)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            color: Colors.black.withValues(alpha: 0.45),
            padding: const EdgeInsets.fromLTRB(6, 13, 6, 6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final option in widget.options) _buildOption(option),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOption(HoverSelectOption option) {
    final selected = option.value == widget.value;
    final pending = option.value == _pendingValue;
    final background = pending
        ? AppColors.arrow.withValues(alpha: 0.38)
        : selected
        ? AppColors.arrow.withValues(alpha: 0.26)
        : Colors.transparent;
    final foreground = pending
        ? Colors.white
        : selected
        ? AppColors.arrow
        : AppColors.primary;
    return Opacity(
      opacity: option.disabled ? 0.45 : 1,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: option.disabled ? null : () => _select(option),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: FaText(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (option.note.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  FaText(
                    option.note,
                    style: const TextStyle(
                      color: Color(0xFFFFD166),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (selected && !pending) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check, size: 16, color: foreground),
                ],
                if (pending) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 44,
                    child: LoadingProgressBar(height: 6, rounded: true),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
