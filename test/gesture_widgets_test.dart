import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memorize_flutter/widgets/mobile_bottom_nav.dart';
import 'package:memorize_flutter/widgets/restart_widget.dart';

void main() {
  testWidgets('nav collapses and returns', (tester) async {
    var visible = true;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(
      builder: (context, setState) => Scaffold(
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => visible = !visible),
          child: const SizedBox.expand(child: Text('empty')),
        ),
        bottomNavigationBar: CollapsibleMobileBottomNav(
          visible: visible,
          child: MobileBottomNav(activeIndex: 0, isLoggedIn: false, onTap: (_) {}),
        ),
      ),
    )));
    expect(find.text('Home'), findsOneWidget);
    final before = tester.getSize(find.byType(CollapsibleMobileBottomNav)).height;
    await tester.tap(find.text('empty'));
    await tester.pumpAndSettle();
    final after = tester.getSize(find.byType(CollapsibleMobileBottomNav)).height;
    expect(before, greaterThan(60));
    expect(after, 0);
    await tester.tap(find.text('empty'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CollapsibleMobileBottomNav)).height, before);
  });

  testWidgets('restart rebuilds subtree state', (tester) async {
    await tester.pumpWidget(const RestartWidget(child: MaterialApp(home: _Counter())));
    await tester.tap(find.text('inc'));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);
    RestartWidget.restartApp(tester.element(find.text('inc')));
    await tester.pump();
    expect(find.text('count 0'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();
  @override State<_Counter> createState() => _CounterState();
}
class _CounterState extends State<_Counter> {
  int n = 0;
  @override Widget build(BuildContext context) => Scaffold(body: Column(children: [
    Text('count $n'),
    TextButton(onPressed: () => setState(() => n++), child: const Text('inc')),
  ]));
}
