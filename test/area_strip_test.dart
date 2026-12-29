import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  for (final width in [320, 360, 390, 430]) {
    testWidgets('Area filters at $width logical pixels', (t) async {
      await t.binding.setSurfaceSize(Size(width.toDouble(), 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      int selected = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
              child: MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(width == 360 ? 1.3 : 1.0),
                ),
                child: StatefulBuilder(
                  builder: (context, update) => ExploreAreaStrip(
                    selected: selected,
                    onSelect: (i) => update(() => selected = i),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      const names = ['This Area', 'Near Me', 'Citywide'];
      Finder tile(String name) => find.byKey(ValueKey('area-filter-$name'));
      for (final (i, label) in names.indexed) {
        expect(t.getTopLeft(tile(label)).dy, t.getTopLeft(tile(names.first)).dy);
        expect(t.getSize(tile(label)).height, greaterThanOrEqualTo(48));
        expect(t.getSize(tile(label)).height, t.getSize(tile(names.first)).height);
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(selected, i);
        for (final name in names) {
          final style = t.widget<Text>(find.text(name)).style!;
          expect(style.fontSize, areaLabelStyle.fontSize);
          expect(style.fontWeight, areaLabelStyle.fontWeight);
          expect(style.color, name == label ? areaSelectionGold : Colors.white);
          final marker = t.widget<Container>(find.byKey(ValueKey('underline-$name')));
          expect(t.getSize(find.byKey(ValueKey('underline-$name'))).width, 64);
          expect((marker.decoration as BoxDecoration).color,
              name == label ? areaSelectionGold : Colors.transparent);
          expect(t.widget<Semantics>(tile(name)).properties.selected, name == label);
        }
        expect(t.takeException(), isNull);
      }
    });
  }
}
