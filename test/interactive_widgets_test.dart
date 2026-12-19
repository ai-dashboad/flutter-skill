import 'package:flutter/material.dart';
import 'package:flutter_skill/flutter_skill.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('inspect lists FilledButton and CheckboxListTile with their keys',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            FilledButton(
              key: const ValueKey('grant'),
              onPressed: () {},
              child: const Text('Grant'),
            ),
            CheckboxListTile(
              key: const ValueKey('consent'),
              value: false,
              onChanged: (_) {},
              title: const Text('Consent'),
            ),
          ],
        ),
      ),
    ));

    final elements = FlutterSkillBinding.findInteractiveElementsForTesting();
    expect(
      elements
          .any((e) => e['key'] == 'grant' && e['widgetType'] == 'FilledButton'),
      isTrue,
    );
    expect(
      elements.any((e) =>
          e['key'] == 'consent' && e['widgetType'] == 'CheckboxListTile'),
      isTrue,
    );
  });

  testWidgets('covered FilledButton and CheckboxListTile still activate',
      (tester) async {
    var grants = 0;
    var consent = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Column(
              children: [
                FilledButton(
                  key: const ValueKey('grant'),
                  onPressed: () => grants++,
                  child: const Text('Grant'),
                ),
                CheckboxListTile(
                  key: const ValueKey('consent'),
                  value: consent,
                  onChanged: (value) => consent = value ?? false,
                  title: const Text('Consent'),
                ),
              ],
            ),
            const ModalBarrier(dismissible: false, color: Color(0x33000000)),
          ],
        ),
      ),
    ));

    // Tap waits on gesture delays and the next frame. Widget tests use a fake
    // clock, so those futures only complete when the tester pumps.
    final grantFuture = FlutterSkillBinding.tapKeyForTesting('grant');
    await tester.pumpAndSettle();
    final grantTap = await grantFuture;
    final consentFuture = FlutterSkillBinding.tapKeyForTesting('consent');
    await tester.pumpAndSettle();
    final consentTap = await consentFuture;

    expect(grantTap['success'], isTrue);
    expect(consentTap['success'], isTrue);
    expect(grants, 1);
    expect(consent, isTrue);
  });
}
