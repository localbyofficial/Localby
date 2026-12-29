import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';

void main() {
  test('Keyword search is available for All and the four feed categories', () {
    for (final category in ['All', 'Local Help', 'Services', letsGo, learnTeach]) {
      expect(feedSearchAvailable(category, mineOnly: false), isTrue);
      expect(feedSearchAvailable(category, mineOnly: true), isFalse);
    }
    for (final category in ['Profile', 'My Alerts', 'Sports']) {
      expect(feedSearchAvailable(category, mineOnly: false), isFalse);
    }
  });
  test('Search is case-insensitive, partial and supports several words', () {
    final post = <String, dynamic>{'text': 'Need AutoCAD training', 'topic': 'Learning', 'customTopic': 'Civil drafting'};
    expect(matchesPostKeyword(post, ' autocad '), isTrue);
    expect(matchesPostKeyword(post, 'CAD'), isTrue);
    expect(matchesPostKeyword(post, 'AUTOCAD   drafting'), isTrue);
    expect(matchesPostKeyword(post, 'autocad cricket'), isFalse);
    expect(matchesPostKeyword(post, '  '), isTrue);
    expect(matchesPostKeyword(post, 'learning'), isTrue);
    expect(matchesPostKeyword(<String, dynamic>{'text': null}, 'autocad'), isFalse);
    expect(matchesPostKeyword(<String, dynamic>{'text': 'Cricket', 'author': 'AutoCAD'}, 'autocad'), isFalse);
  });
}
