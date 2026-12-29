import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  testWidgets('Welcome actions on a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var action = '';
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      bottomNavigationBar: LocalbyBottomNavigation(selectedIndex: 0, onSelected: (_) {}),
      body: Column(children: [
        const SizedBox(height: 132, child: Center(child: LocalbyBrand())),
        Expanded(child: LocalbyWelcomeScreen(
      onUpdate: () => action = 'map',
      onManual: () => action = 'manual',
        )),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Where people help people.'), findsOneWidget);
    expect(find.text('Welcome to Localby!'), findsOneWidget);
    expect(find.byWidgetPredicate((widget) => widget is Image && widget.image is AssetImage &&
      (widget.image as AssetImage).assetName == 'assets/localby_welcome_final.webp'),findsOneWidget);
    final header = tester.getTopLeft(find.byType(LocalbyBrand));
    final bottom = tester.getTopLeft(find.byType(LocalbyBottomNavigation));
    for (final label in ['Update Location', 'Choose area manually']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(LocalbyBrand)), header);
      expect(tester.getTopLeft(find.byType(LocalbyBottomNavigation)), bottom);
      await tester.tap(find.text(label));
      expect(action, label == 'Update Location' ? 'map' : 'manual');
    }
    expect(tester.takeException(), isNull);
  });
}
