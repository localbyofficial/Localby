import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';

Map<String, dynamic> notice(String id, int time, {
  String sender = 'neha', String post = 'post1', String answer = 'root', bool read = false,
}) => <String, dynamic>{
  'id': id, 'questionPath': 'lucalby_areas/area/questions/$post',
  'senderUid': sender, 'answerId': answer, 'createdAt': Timestamp(time, 0), 'read': read,
};

List<List<Map<String, dynamic>>> group(List<Map<String, dynamic>> items) =>
    groupUnreadAlerts(items, (item) => item, (item) => item['id'] as String);

void main() {
  test('six replies from the same sender and post form one card, newest first', () {
    final result = group([for (var i = 0; i < 6; i++) notice('n$i', i)]);
    expect(result, hasLength(1));
    expect(result.single, hasLength(6));
    expect(result.single.first['id'], 'n5');
  });
  test('legacy roots in the same post and peer remain one conversation', () {
    final result = group([notice('a', 1, answer: 'root1'), notice('b', 2, answer: 'root2')]);
    expect(result, hasLength(1));
    expect(result.single.map((item) => item['id']), ['b', 'a']);
  });
  test('different posts and senders remain separate, sorted by latest arrival', () {
    final result = group([
      notice('a', 1), notice('b', 5, post: 'post2'),
      notice('c', 4, sender: 'amit'), notice('d', 3),
    ]);
    expect(result, hasLength(3));
    expect(result.map((items) => items.first['id']), ['b', 'c', 'd']);
    expect(result.last, hasLength(2));
  });
  test('read notices do not contribute to the badge', () {
    final result = group([notice('a', 1), notice('b', 2, read: true)]);
    expect(result.single, hasLength(1));
    expect(result.single.first['id'], 'a');
  });
  test('malformed legacy notices do not merge into unrelated conversations', () {
    final result = group([notice('a', 1, sender: ''), notice('b', 2, sender: '')]);
    expect(result, hasLength(2));
  });
  test('new message moves its conversation to the top and increments count', () {
    final result = group([notice('a', 1), notice('b', 3, sender: 'amit'), notice('c', 4)]);
    expect(result.first.first['id'], 'c');
    expect(result.first, hasLength(2));
  });
}
