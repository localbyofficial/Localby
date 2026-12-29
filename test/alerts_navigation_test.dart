import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  test('Alert filters reuse stored post categories', () {
    expect(matchesFeedCategory('All', 'Local Help'), isTrue);
    expect(matchesFeedCategory('Local Help', 'Local Help'), isTrue);
    expect(matchesFeedCategory('Services', 'Local Help'), isFalse);
    expect(matchesFeedCategory(letsGo, 'Sports'), isTrue);
    expect(matchesFeedCategory(letsGo, 'Rides'), isTrue);
    expect(matchesFeedCategory(learnTeach, 'Learn & Teach'), isTrue);
    expect(matchesFeedCategory(learnTeach, null), isFalse);
  });
  testWidgets('Saved Posts navigation opens the fourth destination on a narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    int? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      bottomNavigationBar: LocalbyBottomNavigation(selectedIndex: 0, onSelected: (value) => selected = value),
    )));
    await tester.tap(find.text('Saved Posts'));
    await tester.pumpAndSettle();
    expect(selected, 3);
    expect(tester.takeException(), isNull);
  });
}
