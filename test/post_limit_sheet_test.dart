import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  for (final manage in [false, true]) {
    testWidgets('Limit sheet returns manage=$manage', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      bool? result;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () async { result = await showActivePostLimit(context); },
          child: const Text('Post')),
      ))));
      await tester.tap(find.text('Post'));
      await tester.pumpAndSettle();
      expect(find.text('Active post limit reached'), findsOneWidget);
      await tester.tap(find.text(manage ? 'Go to My Posts' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(result, manage);
      expect(find.text('Active post limit reached'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
