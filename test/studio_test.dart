import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

void main() {
  testWidgets("Render custom cartoon portraits as PNG", (t) async {
    await t.runAsync(() async {
      for (final index in [0, 39, 89, 120, 170]) {
        final data = await renderStudioPortrait(
          studioEncode([index, 2, 2, 0, 0, 1, 0, 1]),
        );
        expect(data.take(4).toList(), [137, 80, 78, 71]);
      }
    });
  });
  test('Avatar IDs preserve settings and old library', () {
    for (int i = 0; i < 171; i++) {
      final p = [i, 5, 7, 7, 7, 7, 7, 14];
      expect(studioDecode(studioEncode(p)), p);
      expect(avatarIndex(studioEncode(p)), studioEncode(p));
    }
    expect(avatarIndex(23), 23);
    expect(avatarIndex(24), 24);
    expect(avatarIndex(77), 77);
    expect(avatarIndex(78), 0);
    expect(avatarIndex(504300520), 0);
  });
  testWidgets('All portrait assets are bundled', (t) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    expect(
      manifest.listAssets().where((s) => s.startsWith('assets/studio/')).length,
      171,
    );
  });
  testWidgets(
    'Editor has nine male faces, six beards and separate female options',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const MaterialApp(home: AvatarStudio(initial: 0)));
      expect(find.text('Diamond'), findsOneWidget);
      await t.tap(find.text('Beard'));
      await t.pump();
      expect(find.text('Goatee'), findsOneWidget);
      await t.tap(find.text('Face'));
      await t.pump();
      await t.tap(find.text('Female'));
      await t.pump();
      expect(find.text('Beard'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  test('Nearby posts have independent filters and do not merge into chat', () {
    final a = {
      'questionPath': 'lucalby_areas/a/questions/p',
      'senderUid': 'who',
    };
    expect(
      alertConversationKey({...a, 'kind': 'nearby'}, 'p'),
      isNot(alertConversationKey(a, 'r')),
    );
    expect(noticeMatches('All', 'nearby', 'Local Help'), isTrue);
    expect(noticeMatches('Nearby posts', 'nearby', 'Local Help'), isTrue);
    expect(noticeMatches('Messages', 'nearby', 'Local Help'), isFalse);
    expect(noticeMatches('Messages', 'thanks', 'Local Help'), isFalse);
  });
}
