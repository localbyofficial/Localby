import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucalby/main.dart';

void main() {
  const url =
      'https://github.com/piousahuja-rgb/Localby/releases/download/v1.0.10/app-release.apk';
  final data = {
    'tag_name': 'v1.0.10',
    'published_at': '2026-12-27T14:00:00Z',
    'assets': [
      {
        'name': 'app-release.apk',
        'state': 'uploaded',
        'browser_download_url': url,
      },
    ],
  };
  test('Only a newer stable release with an allowed APK is offered', () {
    expect(localbyRelease(data, '1.0.9').download, Uri.parse(url));
    expect(localbyRelease(data, '1.0.10').download, isNull);
    expect(localbyRelease(data, '1.1.0').download, isNull);
    expect(
      localbyRelease({...data, 'prerelease': true}, '1.0.0').download,
      isNull,
    );
    expect(
      localbyRelease({
        ...data,
        'published_at': '2026-01-01T00:00:00Z',
      }, '1.0.0').download,
      isNull,
    );
    expect(
      () => localbyRelease({...data, 'assets': []}, '1.0.0'),
      throwsStateError,
    );
  });
  testWidgets(
    'Later dismisses a version and a newer release can prompt again',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final key = GlobalKey<NavigatorState>();
      var version = '1.0.10';
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: key,
          home: const Scaffold(),
          builder: (context, child) => LocalbyUpdateMonitor(
            navigatorKey: key,
            check: () async => (version: version, download: Uri.parse(url)),
            child: child!,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);
      await t.tap(find.text('Later'));
      await t.pumpAndSettle();
      await t.pump(const Duration(minutes: 15));
      await t.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      version = '1.0.11';
      await t.pump(const Duration(minutes: 15));
      await t.pumpAndSettle();
      expect(find.text('Update now'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
