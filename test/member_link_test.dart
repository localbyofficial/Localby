import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';
import 'package:material_ui/material_ui.dart';

class _Viewer extends Fake implements User {
  @override
  String get uid => 'viewer';
}

class _Routes extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

void main() {
  for (final avatar in [true, false]) {
    testWidgets(
      'Opens peer from ${avatar ? "avatar" : "name"} without triggering parent',
      (t) async {
        final routes = _Routes();
        final user = _Viewer();
        var openedChat = false;
        await t.pumpWidget(
          MaterialApp(
            navigatorObservers: [routes],
            home: Scaffold(
              appBar: AppBar(
                title: InkWell(
                  onTap: () {
                    openedChat = true;
                  },
                  child: MemberProfileLink(
                    viewer: user,
                    uid: 'peer',
                    child: const Row(
                      children: [CircleAvatar(), Text('Sachin')],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(avatar ? find.byType(CircleAvatar) : find.text('Sachin'));
        expect(openedChat, isFalse);
        expect(routes.pushed.length, 2);
        // Inspect the destination before its Firestore subscriptions start.
        final route = routes.pushed.last as MaterialPageRoute<void>;
        final page =
            route.builder(t.element(find.byType(AppBar))) as PublicMemberPage;
        expect(page.uid, 'peer');
        expect(page.user, user);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
