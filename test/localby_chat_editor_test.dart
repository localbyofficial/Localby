import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart' as app;
import 'package:lucalby/localby_post_card.dart';

void main() {
  testWidgets('Only avatar and name open the other profile', (tester) async {
    int taps = 0;
    void open() { taps++; }
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LocalbyPostCard(
      avatar: const Icon(Icons.person), onProfile: open,
      author: InkWell(onTap: open, child: const Text('Member')),
      metadata: '1 hour ago', city: 'Gurgaon', body: 'Test post',
      tags: const Text('Local Help'), menu: const Icon(Icons.more_vert),
      actions: const Text('Message'),
    ))));
    for (final label in ['Gurgaon','1 hour ago','Local Help']) {
      await tester.tap(find.text(label),warnIfMissed:false);
    }
    expect(taps,0);
    await tester.tap(find.byIcon(Icons.person));
    await tester.tap(find.text('Member'));
    expect(taps,2);
  });

  testWidgets('Writing heading respects selections and opens the editor', (tester) async {
    final focus=FocusNode();
    final controller=TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(controller.dispose);
    Widget form(bool ready)=>MaterialApp(home:Scaffold(body:app.PostEditor(
      area:ready?const app.Area('Gurgaon','B Block'):null,category:'Local Help',
      focus:focus,controller:controller,limit:500,busy:false,fill:true)));
    await tester.pumpWidget(form(false));
    await tester.tap(find.byType(TextField),warnIfMissed:false);
    await tester.pump();
    expect(focus.hasFocus,false);
    await tester.pumpWidget(form(true));
    final hint = find.text('Write your post....');
    final start = tester.getTopLeft(hint);
    expect(start.dy, closeTo(tester.getTopLeft(find.byType(TextField)).dy, 1));
    await tester.tapAt(tester.getCenter(hint));
    await tester.pump();
    expect(focus.hasFocus,true);
    await tester.enterText(find.byType(TextField),'Need a plumber');
    await tester.pump();
    expect(find.text('Examples'),findsNothing);
    expect(controller.text,'Need a plumber');
    expect(hint, findsNothing);
    expect(find.text('14/500'), findsOneWidget);
    expect(focus.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(hint, findsOneWidget);
    expect(find.text('Examples'), findsOneWidget);
    expect(find.text('0/500'), findsOneWidget);
    expect(tester.getTopLeft(hint), start);
  });

  test('Post cards use Medium without changing size or detail text', () {
    expect(PostTypeStyle.body.fontWeight, FontWeight.w400);
    final style = PostTypeStyle.feedBody(320);
    expect(style, PostTypeStyle.body.copyWith(fontWeight: FontWeight.w500));
    for (final width in [240.0, 320.0, 480.0]) {
      expect(PostTypeStyle.feedBody(width), style);
    }
    expect(style.fontFamily, 'LocalbyPostInter');
    expect(style.fontSize, 15);
    expect(style.fontWeight, FontWeight.w500);
    expect(style.height! * style.fontSize!, closeTo(22, 0.001));
    expect(style.letterSpacing, 0);
    expect(style.color, const Color(0xFF0F172A));
  });
}
