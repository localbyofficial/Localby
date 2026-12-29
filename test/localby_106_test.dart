import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart' as app;
import 'package:lucalby/localby_post_card.dart';

void main() {
  test('My Posts shows the saved area and city once', () {
    expect(app.myPostLocation(app.locationKey('Gurgaon', 'B Block, DLF Phase 3')),
        'B Block, DLF Phase 3, Gurugram');
    expect(app.myPostLocation(app.locationKey('Gurugram', 'Sector-42, Gurugram')),
        'Sector 42, Gurugram');
    expect(app.myPostLocation('gurugram|'), 'Gurugram');
    expect(app.myPostLocation('gurugram|%ZZ'), 'Gurugram');
    expect(app.myPostLocation(null), isEmpty);
  });

  testWidgets('Long owner location wraps between the header and category', (tester) async {
    const address = 'B Block, DLF Phase 3, near Cyber City Metro Station, Gurugram';
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: SizedBox(width: 280,
        child: LocalbyPostCard(
          avatar: Icon(Icons.person),
          author: Text('Kartik Ahuja'),
          metadata: '1 min ago',
          postingLocation: address,
          menu: Icon(Icons.more_vert),
          tags: Text('Local Help'),
          body: 'I need a house',
          actions: SizedBox(),
        ),
      )),
    )));
    final location = find.text(address);
    final time = find.text('1 min ago');
    expect(tester.widget<Text>(location).style, tester.widget<Text>(time).style);
    final rect = tester.getRect(location);
    expect(rect.top, greaterThan(tester.getRect(time).bottom));
    expect(rect.top, greaterThan(tester.getRect(find.byIcon(Icons.more_vert)).bottom));
    expect(rect.height, greaterThan(16));
    expect(rect.bottom, lessThan(tester.getRect(find.text('Local Help')).top));
    expect(tester.takeException(), isNull);
  });
}
