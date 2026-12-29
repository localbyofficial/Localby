part of 'main.dart';

const helpingLevels = <(int, String, IconData, Color)>[
  (10, 'Helping Hand', Icons.handshake_outlined, Color(0xff13775d)),
  (50, 'Rising Star', Icons.star_rounded, Color(0xffb16b00)),
  (150, 'Community Helper', Icons.groups_rounded, Color(0xff466782)),
  (300, 'Helping Hero', Icons.workspace_premium, Color(0xffbf7800)),
  (600, 'Community Champion', Icons.emoji_events, Color(0xffa95a09)),
  (1000, 'Localby Legend', Icons.diamond_outlined, Color(0xff1b76b4)),
];
int helpingLevel(int count) =>
    helpingLevels.where((v) => rewardPoints(count) >= v.$1).length;
String rewardBadge(int count) =>
    helpingLevel(count) == 0 ? '' : helpingLevels[helpingLevel(count) - 1].$2;
DocumentReference<Map<String, dynamic>> _rewardRef(String uid) =>
    communityDb.collection('localby_rewards').doc(uid);
int _total(Map<String, dynamic>? d) =>
    (d?['count'] as int? ?? 0) + (d?['legacy'] as int? ?? 0);
final _badgeCache = _AuthorCache<int>(
  (uid) async => _total(
    (await _rewardRef(uid).get(const GetOptions(source: Source.server))).data(),
  ),
  ttl: const Duration(minutes: 1),
);

Widget _medal(int count, {double size = 19}) {
  if (count < 1) return const SizedBox.shrink();
  final tier = helpingLevels[helpingLevel(count) - 1];
  return Tooltip(
    message: tier.$2,
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: EdgeInsets.all(size * .11),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xfffff0bd),
      ),
      child: Icon(tier.$3, size: size, color: tier.$4),
    ),
  );
}

Widget _withMedal(User viewer, Object? uid, Widget name) {
  if (uid is! String || uid.isEmpty || uid.contains('/')) return name;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: name),
      FutureBuilder<int?>(
        key: ValueKey((viewer.uid, uid)),
        future: _badgeCache.lookup(viewer.uid, uid),
        builder: (_, s) => _medal(s.data ?? 0, size: 15),
      ),
    ],
  );
}

class _RewardsPageState extends State<RewardsPage> {
  late var stream = _rewardRef(widget.user.uid)
      .snapshots(includeMetadataChanges: true);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My Rewards')),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, s) {
        if (s.hasError) {
          return Center(
            child: TextButton.icon(
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(
                () =>
                    stream = _rewardRef(widget.user.uid)
                        .snapshots(includeMetadataChanges: true),
              ),
              label: Text(
                s.error is FirebaseException &&
                        (s.error as FirebaseException).code ==
                            'permission-denied'
                    ? 'Rewards access unavailable. Check sign-in and Firebase rules. Retry'
                    : 'Rewards could not load. Retry',
              ),
            ),
          );
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return RewardsView(count: _total(s.data!.data()), uid: widget.user.uid);
      },
    ),
  );
}

class RewardsView extends StatelessWidget {
  final String? uid;
  const RewardsView({super.key, required this.count, this.uid});
  final int count;
  @override
  Widget build(BuildContext context) {
    final level = helpingLevel(count), points = rewardPoints(count);
    final next = level < helpingLevels.length ? helpingLevels[level] : null;
    final fraction = next == null ? 1.0 : points / next.$1;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: brand,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: gold),
          ),
          child: Row(
            children: [
              if (level > 0)
                _medal(count, size: 46)
              else
                const Icon(Icons.handshake_outlined, color: gold, size: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      level == 0 ? 'Help a neighbour' : rewardBadge(count),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      level == 0 ? 'Earn your first badge' : 'Level $level',
                      style: const TextStyle(
                        color: gold,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '$points Helping Points',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            color: brand,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: fraction,
          minHeight: 11,
          color: gold,
          backgroundColor: const Color(0xffdfe6ef),
          borderRadius: BorderRadius.circular(10),
        ),
        const SizedBox(height: 8),
        Text(
          next == null
              ? 'Highest level reached'
              : '${(fraction * 100).floor()}% · ${next.$1 - points} more points to reach ${next.$2}',
          textAlign: TextAlign.center,
        ),
        ListTile(
          leading: const Icon(Icons.handshake_outlined, color: amberInk),
          title: Text('$count Thanks received'),
        ),
        if (uid != null)
          ExpansionTile(
            title: const Text('Recent rewards'),
            children: [
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _rewardRef(uid!)
                    .collection('history')
                    .orderBy('createdAt', descending: true)
                    .limit(20)
                    .snapshots(),
                builder: (context, s) {
                  if (s.hasError) {
                    return const Text('History unavailable. Check access.');
                  }
                  if (!s.hasData) return const LinearProgressIndicator();
                  if (s.data!.docs.isEmpty) {
                    return const Text('New Thanks will appear here.');
                  }
                  return Column(
                    children: [
                      for (final d in s.data!.docs)
                        ListTile(
                          title: const Text('Thank You received'),
                          subtitle: Text(replyTimeLabel(d.data()['createdAt'])),
                          trailing: const Text('+10 points'),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        const Divider(),
        const Text(
          'Badge levels',
          style: TextStyle(
            color: brand,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
        for (final tier in helpingLevels)
          ListTile(
            dense: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            tileColor: tier.$2 == rewardBadge(count)
                ? const Color(0xfffff2cd)
                : null,
            leading: Icon(tier.$3, color: tier.$4),
            title: Text(tier.$2),
            trailing: Text('${tier.$1}'),
          ),
        const Text(
          'Each eligible Thank You earns 10 points. One per post and one between the same two members every 7 days. Badges recognise help, not identity verification. Points have no cash value.',
          style: TextStyle(color: Colors.black54, fontSize: 12),
        ),
      ],
    );
  }
}

class _PrivacyLine extends StatelessWidget {
  const _PrivacyLine(this.viewer, this.peer);
  final User viewer;
  final Object? peer;
  @override
  Widget build(BuildContext context) => SyncedAuthor(
    viewer: viewer,
    uid: peer,
    fallback: 'the other member',
    builder: (name) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock_outline, color: brand, size: 14),
          const SizedBox(width: 5),
          Flexible(
            child: MemberProfileLink(viewer:viewer,uid:peer,child:Text(
              'Only you and $name can see this chat.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: brand, fontSize: 11),
            )),
          ),
        ],
      ),
    ),
  );
}

class _SendThanks extends StatefulWidget {
  const _SendThanks({
    required super.key,
    required this.user,
    required this.post,
    required this.peer,
    required this.proof,
  });
  final User user;
  final DocumentReference<Map<String, dynamic>> post;
  final String peer;
  final ValueNotifier<String?> proof;
  @override
  State<_SendThanks> createState() => _SendThanksState();
}

class _SendThanksState extends State<_SendThanks> {
  late final stream = widget.post
      .collection('thanks_by')
      .doc(widget.user.uid)
      .collection('to')
      .doc(widget.peer)
      .snapshots();
  bool busy = false, sent = false;
  Future<void> send() async {
    if (busy || sent) return;
    setState(() => busy = true);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Did this member help you?'),
          content: const Text(
            'Send 10 Helping Points? You can thank this member once for this post. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Send Thanks'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || widget.proof.value == null) return;
      final token = await widget.user.getIdToken(true);
      if (!mounted ||
          token == null ||
          FirebaseAuth.instance.currentUser?.uid != widget.user.uid) {
        return;
      }
      final project = Firebase.app().options.projectId;
      final response = await http
          .post(
            Uri.https(
              'us-central1-$project.cloudfunctions.net',
              '/localbySendThanks',
            ),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'data': {
                'peer': widget.peer,
                'path': widget.post.path,
                'answerId': widget.proof.value,
              },
            }),
          )
          .timeout(const Duration(seconds: 35));
      if (response.statusCode != 200) {
        if (mounted) {
          message(
            context,
            response.statusCode == 404
                ? 'Thanks service not installed. Please contact support.'
                : response.statusCode == 401
                ? 'Sign in again to send Thanks.'
                : 'Thanks service unavailable. Please retry.',
          );
        }
        return;
      }
      final result = jsonDecode(response.body);
      final status = (result['result'] ?? result['data'])?['status'];
      if (!mounted) return;
      if (status == 'sent') {
        sent = true;
        _badgeCache.clear();
        message(context, 'Thanks sent! 10 Helping Points awarded.');
      } else if (status == 'cooldown') {
        message(context, 'Only one Thanks between you two every 7 days.');
      } else if (status == 'conversation') {
        message(context, 'You both need to send a message first.');
      } else {
        message(
          context,
          'Thanks unavailable. Check your account and conversation.',
        );
      }
    } catch (_) {
      if (mounted) {
        message(
          context,
          'Could not confirm. Check Thanks Sent before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, s) {
          final done = sent || s.data?.exists == true;
          return ValueListenableBuilder<String?>(
            valueListenable: widget.proof,
            builder: (context, proof, child) {
              final enabled = proof != null && !busy && !done;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: done
                      ? 'Thanks Sent'
                      : proof == null
                      ? 'Exchange messages first'
                      : 'Send Thanks',
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: brand,
                      disabledBackgroundColor: done
                          ? const Color(0xffffedb7)
                          : Colors.white24,
                      disabledForegroundColor: done ? brand : Colors.white70,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: enabled ? send : null,
                    icon: Icon(
                      done ? Icons.check : Icons.handshake_outlined,
                      size: 16,
                    ),
                    label: Text(
                      done
                          ? 'Thanks Sent'
                          : busy
                          ? 'Sending…'
                          : 'Send Thanks',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
}
