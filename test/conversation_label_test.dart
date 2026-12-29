import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Conversation size and position stay stable during loading', (
    t,
  ) async {
    for (final scale in [1.0, 1.3]) {
      Rect? first;
      for (final label in [
        PostConversationLabel.loading,
        'Conversation (0)',
        'Conversation (12)',
        'Conversation (100+)',
      ]) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 166,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const Icon(Icons.chat_bubble_outline, size: 20),
                        const SizedBox(width: 5),
                        Flexible(child: PostConversationLabel(label)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final rect = t.getRect(find.byType(PostConversationLabel));
        first ??= rect;
        expect(rect, first);
        expect(t.widget<Text>(find.byType(Text).last).style!.fontSize, 14);
        expect(t.takeException(), isNull);
      }
    }
  });
}
