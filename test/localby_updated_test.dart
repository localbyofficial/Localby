import 'package:lucalby/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:shared_preferences/shared_preferences.dart';

class Demo extends Fake implements User {
  @override
  String get uid => 'demo';
}

void main() {
  testWidgets('City selection returns only the selected city', (t) async {
    Area? value;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                value = await showModalBottomSheet<Area>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => const BrowsePostsSheet(
                    current: Area('Gurugram', 'B Block'),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Select a city'));
    await t.pumpAndSettle();
    expect(find.text('View City Posts'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Gurgaon');
    await t.pumpAndSettle();
    await t.tap(find.text('Gurugram').first);
    await t.pumpAndSettle();
    await t.tap(find.text('View City Posts'));
    await t.pumpAndSettle();
    expect(value?.city, 'Gurugram');
    expect(value?.name, '');
  });
  testWidgets(
    'Draft can be saved and resumed, location must be confirmed again',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => Navigator.push(
                  ctx,
                  MaterialPageRoute(
                    builder: (_) => AskPage(
                      area: null,
                      user: Demo(),
                      initialCategory: 'Services',
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final editor = t.widget<PostEditor>(find.byType(PostEditor));
      expect(editor.selectionsReady, false);
      expect(t.widget<TextField>(find.byType(TextField)).enabled, false);
      editor.controller.text = 'Can someone help me?';
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Keep writing'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save as draft'));
      await t.pumpAndSettle();
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      await t.tap(find.text('Resume saved draft'));
      await t.pumpAndSettle();
      expect(
        t.widget<PostEditor>(find.byType(PostEditor)).controller.text,
        'Can someone help me?',
      );
      expect(t.widget<TextField>(find.byType(TextField)).enabled, false);
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await t.tap(find.text('Discard'));
      await t.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getString(
          'localby.post.draft.v1.demo',
        ),
        isNull,
      );
    },
  );

  testWidgets('Writing stays locked until the last required selection', (
    t,
  ) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    for (final category in ['Services', letsGo, learnTeach]) {
      for (final ready in [false, true, false]) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PostEditor(
                category: category,
                area: const Area('Gurugram', 'B Block'),
                controller: controller,
                focus: focus,
                limit: 500,
                busy: false,
                selectionsReady: ready,
              ),
            ),
          ),
        );
        expect(find.text('Examples'), findsOneWidget);
        expect(t.widget<TextField>(find.byType(TextField)).enabled, ready);
        expect(
          find.text('You can start writing now.'),
          ready ? findsOneWidget : findsNothing,
        );
      }
    }
  });
  test('Citywide title uses the display name', () {
    expect(
      areaHeading(
        const Area('Gurgaon', 'B Block'),
        citywide: true,
        nearby: false,
      ),
      'Posts across Gurugram',
    );
  });
}
