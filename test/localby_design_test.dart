import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as maps;

class _PreviewUser extends Fake implements User {
  @override
  String get uid => 'local-test';
}

void composerTests() {
  for (final width in [320.0, 390.0]) {
    testWidgets(
      'Create post at $width keeps title, header and navigation usable',
      (t) async {
        await t.binding.setSurfaceSize(Size(width, width == 320 ? 640 : 844));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.pumpWidget(
          MaterialApp(home: AskPage(area: null, user: _PreviewUser())),
        );
        await t.pumpAndSettle();
        expect(find.text('Create your post'), findsOneWidget);
        expect(find.text('Select location'), findsOneWidget);
        expect(find.text('Post to neighbors'), findsOneWidget);
        expect(find.text('Saved Posts'), findsOneWidget);
        expect(find.text('Post'), findsNothing);
        expect(t.takeException(), isNull);
        final top = t.getTopLeft(find.byType(LocalbyBrand));
        await t.tap(find.text('Select category'));
        await t.pumpAndSettle();
        await t.tap(find.text('Services').last);
        await t.pumpAndSettle();
        expect(find.text('Choose service'), findsOneWidget);
        expect(find.text(postExamples['Services']!.first), findsOneWidget);
        await t.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -240),
        );
        await t.pumpAndSettle();
        expect(t.getTopLeft(find.byType(LocalbyBrand)), top);
        expect(t.takeException(), isNull);
      },
    );
  }
}

void main() {
  composerTests();
  const pin = maps.LatLng(28.4595, 77.0266);
  test('Fresh useful GPS and no raw coordinates on posts', () {
    expect(validFix(28, 77, 230), false);
    expect(validFix(28, 77, 20), true);
    expect(validFix(double.nan, 77, 12), false);
    expect(postLocationFields(null), isEmpty);
    expect(
      postLocationFields(pin).keys,
      unorderedEquals(['gridX', 'gridY', 'feedTile']),
    );
  });
  test('A Block to Sector 28 and back, including tile boundaries', () {
    for (final meters in [200, 500, 900, 1500, 2500, 4000]) {
      final other = maps.LatLng(pin.latitude - meters / 111195, pin.longitude);
      for (final pair in [(pin, other), (other, pin)]) {
        final data = postLocationFields(pair.$2);
        for (final km in [1, 3]) {
          final expected = meters <= km * 1000;
          if (expected) {
            expect(nearbyTiles(pair.$1, km), contains(data['feedTile']));
          }
          for (final same in [true, false]) {
            expect(
              matchesPostRadius(data, pair.$1, km, legacyMatch: same),
              expected,
              reason: '$meters m, $km km, same=$same',
            );
          }
        }
      }
    }
    expect(matchesPostRadius({}, pin, 1, legacyMatch: true), true);
    expect(matchesPostRadius({}, pin, 1, legacyMatch: false), false);
  });
  testWidgets(
    'Editor locks, shows examples, unlocks and hides examples when typing',
    (t) async {
      final c = TextEditingController();
      final focus = FocusNode();
      addTearDown(c.dispose);
      addTearDown(focus.dispose);
      Future<void> show(Area? area, String type) => t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PostEditor(
                area: area,
                category: type,
                controller: c,
                focus: focus,
                limit: 500,
                busy: false,
              ),
            ),
          ),
        ),
      );
      await show(null, '');
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.text('Examples'), findsOneWidget);
      expect(
        postExamples['Local Help']!.first,
        startsWith('Does anyone travel'),
      );
      expect(postExamples['Local Help']!, hasLength(4));
      const a = Area('Gurugram', 'A Block');
      for (final pair in [(a, ''), (null, 'Local Help')]) {
        await show(pair.$1, pair.$2);
        expect(t.widget<TextField>(find.byType(TextField)).enabled, false);
      }
      await show(a, 'Local Help');
      expect(find.text('You can start writing now.'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      await t.enterText(find.byType(TextField), 'Hello');
      await t.pump();
      expect(find.text('Examples'), findsNothing);
      expect(find.text('5/500'), findsOneWidget);
      await t.enterText(find.byType(TextField), '');
      await t.pump();
      expect(find.text('Examples'), findsOneWidget);
    },
  );
  testWidgets('Composer navigation has only four working destinations', (
    t,
  ) async {
    final taps = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LocalbyBottomNavigation(
            composing: true,
            selectedIndex: -1,
            onSelected: taps.add,
          ),
        ),
      ),
    );
    expect(find.text('Post'), findsNothing);
    for (final title in ['Home', 'My Posts', 'Saved Posts', 'Profile']) {
      await t.tap(find.text(title));
    }
    expect(taps, [0, 1, 3, 4]);
  });
}
