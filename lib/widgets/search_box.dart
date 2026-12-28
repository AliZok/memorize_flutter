import 'package:flutter/material.dart';

import '../services/language_service.dart';
import '../theme/app_colors.dart';
import 'fa_text.dart';

class SearchBox extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;

  const SearchBox({
    super.key,
    required this.value,
    required this.onChanged,
    this.focusNode,
  });

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(SearchBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Full-width row of the sticky filter group (Ali, 24 Dec
    // 2026); same field, handler and styling as before.
    final s = S.of(context);
    return TextField(
      controller: _controller,
      textAlign: s.align,
      focusNode: widget.focusNode,
      onChanged: widget.onChanged,
      style: const TextStyle(color: Color(0xFF0E0B3B), fontSize: 16),
      decoration: InputDecoration(
        label: FaText(s.searchPhrase),
        labelStyle: const TextStyle(color: Color(0xFF084A90)),
        filled: true,
        fillColor: AppColors.searchField,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
