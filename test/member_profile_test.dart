import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';

void main() {
  test('Public profile can opt in without appearing nearby', () {
    expect(memberProfileVisible({'discoverable': false, 'profileVisible': true}), isTrue);
    expect(memberProfileVisible({'discoverable': true}), isTrue);
  });
  test('Private, missing and gender-only records stay private', () {
    expect(memberProfileVisible(null), isFalse);
    expect(memberProfileVisible({'gender': 'Male', 'discoverable': false}), isFalse);
    expect(memberProfileVisible({'profileVisible': false, 'discoverable': true}), isFalse);
  });
  test('Only active approved public posts by this author qualify', () {
    final post = <String,dynamic>{'uid': 'a', 'status': 'approved'};
    expect(memberPublicPost(post, 'a'), isTrue);
    expect(memberPublicPost(post, 'b'), isFalse);
    for (final change in [{'private':true},{'visibility':'private'},{'status':'pending'},{'planClosed':true},{'status':'removed'}]) {
      expect(memberPublicPost({...post,...change}, 'a'), isFalse);
    }
  });
}
