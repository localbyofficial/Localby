import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  const area = Area('Gurugram', 'A Block');
  test('Headings follow the selected location and scope', () {
    expect(areaHeading(area, citywide: false, nearby: false), 'Posts in A Block');
    expect(areaHeading(area, citywide: false, nearby: true), 'Posts within 3 km of A Block');
    expect(areaHeading(area, citywide: true, nearby: false), 'Posts across Gurugram');
  });

  test('Posting requires a locality and valid text', () {
    expect(canSubmitPost(null, 'Hello!', 500), isFalse);
    expect(canSubmitPost(const Area('Gurugram',''), 'Hello!', 500), isFalse);
    expect(canSubmitPost(area, ' hi ', 500), isFalse);
    expect(canSubmitPost(area, 'Hello!', 500), isTrue);
    expect(canSubmitPost(area, 'x' * 481, 480), isFalse);
    expect(canSubmitPost(area, 'x' * 501, 500), isFalse);
  });

  testWidgets('GPS starts on tap only and requires confirmation', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var calls = 0;
    Area? result;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        result = await showModalBottomSheet<Area>(
          context: context, isScrollControlled: true, builder: (_) =>
            PostingAreaSheet(hint: area, locate: () async { calls++; return area; }));
      }, child: const Text('Choose posting area'))))));
    await t.tap(find.text('Choose posting area'));
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.text('Post in another area'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.tap(find.text('Use current location'));
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(result, isNull);
    expect(find.text(area.label), findsOneWidget);
    await t.tap(find.text('Confirm area'));
    await t.pumpAndSettle();
    expect(result, same(area));
    expect(t.takeException(), isNull);
  });
}
