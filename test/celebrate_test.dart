import 'package:duetrack/src/ui/theme.dart';
import 'package:duetrack/src/ui/widgets/celebrate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('paid-off celebration shows and closes', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => showLoanClosed(c, name: 'Zype', paid: 34407, emis: 9),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Zype is paid off!'), findsOneWidget);
    expect(find.textContaining('All 9 EMIs done'), findsOneWidget);
    await t.tap(find.text('Nice!'));
    await t.pumpAndSettle();
    expect(find.text('Zype is paid off!'), findsNothing);
  });
}
