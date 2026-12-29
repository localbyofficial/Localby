import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  test('one award earns ten points and tier changes only at boundary', () {
    expect(rewardBadge(0), '');
    expect(rewardPoints(35), 350);
    for (final (i, threshold) in [1, 5, 15, 30, 60, 100].indexed) {
      expect(helpingLevel(threshold - 1), i);
      expect(helpingLevel(threshold), i + 1);
    }
    expect(rewardBadge(35), 'Helping Hero');
    expect(rewardBadge(1000), 'Localby Legend');
  });
  test('Thanks never merges with message alerts', () {
    final d = {'senderUid': 'p', 'questionPath': 'lucalby_areas/a/questions/q'};
    expect(
      alertConversationKey({...d, 'kind': 'thanks'}, 't'),
      isNot(alertConversationKey(d, 'r')),
    );
  });
  testWidgets('small phone, starting, progress and last tier', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    for (final n in [0, 35, 100]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RewardsView(count: n)),
        ),
      );
      expect(find.text('${n * 10} Helping Points'), findsOneWidget);
      if (n == 35) {
        expect(find.textContaining('250 more points'), findsOneWidget);
      }
      if (n == 100) expect(find.text('Highest level reached'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets(
    'area filters fit a narrow phone and respond to taps',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const labels = ['This Area', 'Near Me', 'Citywide'];
      final taps = <int>[];
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Padding(
        padding: const EdgeInsets.all(16),
        child: ExploreAreaStrip(selected: 0, onSelect: taps.add),
      ))));
      for (final label in labels) {
        await tester.tap(find.text(label));
        await tester.pump();
      }
      expect(taps, [0, 1, 2]);
      expect(tester.takeException(), isNull);
    },
  );
}
