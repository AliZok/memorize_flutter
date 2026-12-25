import 'package:flutter/material.dart';

/// Full app restart (Ali, 25 Dec 2026): swipe down on the home
/// phrase display restarts the app from the beginning. Changing
/// the key rebuilds the whole subtree below — providers,
/// navigation and screens are recreated exactly as on a cold
/// start, while platform services initialised in main()
/// (Supabase, audio session, local storage) stay alive.
class RestartWidget extends StatefulWidget {
  final Widget child;

  const RestartWidget({super.key, required this.child});

  static void restartApp(BuildContext context) {
    context.findAncestorStateOfType<_RestartWidgetState>()?.restartApp();
  }

  @override
  State<RestartWidget> createState() => _RestartWidgetState();
}

class _RestartWidgetState extends State<RestartWidget> {
  Key _key = UniqueKey();

  void restartApp() => setState(() => _key = UniqueKey());

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: _key, child: widget.child);
}
