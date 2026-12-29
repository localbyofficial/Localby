import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';

void main() {
  test('Moderation, plan closure and expiry', () {
    for (final status in ['pending','approved']) {
      expect(activePost({'status':status}), isTrue);
    }
    for (final status in ['rejected','removed','expired','deleted']) {
      expect(activePost({'status':status}), isFalse);
    }
    expect(activePost({'status':'approved','planClosed':true}), isFalse);
  });
}
