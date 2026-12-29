import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart' as app;

void main() {
  testWidgets('Home address wraps without covering Change Location', (tester) async {
    const address = 'Sector 28, Gurugram';
    for (final width in [280.0, 320.0, 390.0]) {
      for (final scale in [1.0, 1.3]) {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SizedBox(width: width, child: app.FeedLocationRow(
            address: address, radiusKm: 1, onChange: () {},
          )),
        ))));
        final label = find.byWidgetPredicate((w) =>
            w is RichText && w.text.toPlainText() == address);
        final text = tester.widget<RichText>(label);
        expect(text.softWrap, isTrue);
        expect(text.maxLines, isNull);
        expect(tester.getRect(label).right,
            lessThan(tester.getRect(find.text('Change Location')).left));
        if (width == 280) {
          expect(tester.getSize(label).height, greaterThan(20 * scale));
        }
        expect(tester.takeException(), isNull);
      }
    }
  });
}
