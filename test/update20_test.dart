import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() {
  test('Post notification can open without chat or answer ID', () {
    final p = {
      'kind': 'nearby',
      'recipientUid': 'u',
      'questionPath': 'lucalby_areas/u/questions/post',
      'noticeId': 'nearby_${'a' * 64}',
      'zone': '3',
    };
    expect(validNearbyPush(p), true);
    expect(validNearbyPush({...p, 'zone': 'all'}), false);
    expect(
      validNearbyPush({...p, 'questionPath': 'localby_profiles/u'}),
      false,
    );
    expect(validNearbyPush({...p, 'noticeId': 'wrong'}), false);
  });
  test('day headers handle year boundaries', () {
    expect(
      noticeDay(
        Timestamp.fromDate(DateTime(2025, 12, 31)),
        now: DateTime(2026, 1, 1),
      ),
      'Yesterday',
    );
  });
  testWidgets('Four notification filters fit and work', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    String chosen = '';
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoticeBar(filter: 'All', onSelect: (s) => chosen = s),
        ),
      ),
    );
    expect(find.text('Plans'), findsNothing);
    for (final s in ['All', 'New Post', 'Messages', 'Thanks']) {
      await t.tap(find.text(s));
      expect(chosen, s == 'New Post' ? 'Nearby posts' : s);
    }
    expect(t.takeException(), isNull);
  });
  testWidgets('Avatar tabs and save on a small screen', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 620));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: IllustratedAvatarPicker(initial: 8)),
      ),
    );
    expect(
      t.getTopLeft(find.text('Create Avatar')).dy,
      lessThan(t.getTopLeft(find.text('Save Avatar')).dy),
    );
    expect(find.text('Save Avatar').hitTestable(), findsOneWidget);
    await t.tap(find.text('Create Avatar'));
    await t.pump();
    expect(find.text('Beard'), findsOneWidget);
    await t.tap(find.text('Local Avatars'));
    await t.pump();
    expect(find.text('Beard'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
