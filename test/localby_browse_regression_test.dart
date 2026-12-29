import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart' as app;

void main() {
  testWidgets('Area filters work at 320 logical pixels', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
      width: 320,
      child: app.ExploreAreaStrip(selected: 0, onSelect: taps.add),
    ))));
    for (final title in ['This Area', 'Near Me', 'Citywide']) {
      await tester.tap(find.text(title));
      await tester.pump();
    }
    expect(taps, [0, 1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('City-only selection requires a locality for both local filters', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
        app.ExploreAreaStrip(selected: 2, cityOnly: true, onSelect: taps.add))));
    await tester.tap(find.text('This Area'));
    await tester.tap(find.text('Near Me'));
    expect(taps, isEmpty);
  });

  testWidgets('Save stays visible on a short avatar editor', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 350));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: app.IllustratedAvatarPicker(initial: 0),
    )));
    await tester.tap(find.text('Create Avatar'));
    await tester.pump();
    expect(find.text('Save Avatar').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
