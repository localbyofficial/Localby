part of 'main.dart';

// Both message lists are newest-first, displayed in reverse.
int _lastReadIndex(List<_ChatDoc> docs, String uid) => docs.indexWhere(
  (doc) => doc.data()['unsent'] != true && doc.data()['uid'] == uid && doc.data()['seenAt'] is Timestamp,
);

Widget _messageBubble(
  User user,
  bool owner,
  List<_ChatDoc> docs,
  int i,
  int lastRead, {bool restricted=false}
) {
  final doc = docs[i];
  final d = doc.data();
  if (d['unsent'] == true) return const SizedBox.shrink();
  final mine = d['uid'] == user.uid;
  final stamp = d['createdAt'];
  final pending = stamp is! Timestamp;
  final seen = !restricted && d['seenAt'] is Timestamp;
  final time = stamp is Timestamp ? stamp.toDate().toLocal() : null;
  final clock = time == null
      ? ''
      : '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')} ${time.hour < 12 ? "AM" : "PM"}';
  bool grouped(int index) {
    if (index < 0 || index >= docs.length) return false;
    final other = docs[index].data();
    final at = other['createdAt'];
    return other['uid'] == d['uid'] &&
        (time == null ||
            at is! Timestamp ||
            time.difference(at.toDate()).abs() < const Duration(minutes: 5));
  }

  final above = grouped(i + 1), below = grouped(i - 1);
  const round = Radius.circular(15), tight = Radius.circular(5);
  final radius = BorderRadius.only(
    topLeft: !mine && above ? tight : round,
    topRight: mine && above ? tight : round,
    bottomLeft: !mine && below ? tight : round,
    bottomRight: mine && below ? tight : round,
  );
  const blue = Color(0xff1265c5), muted = Color(0xff64748b);
  const meta = TextStyle(
    fontFamily: PostTypeStyle.family,
    fontSize: 11,
    height: 1.4,
    fontWeight: FontWeight.w500,
    color: muted,
  );
  final message = Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      borderRadius: radius,
      color: mine ? const Color(0xfffff7e0) : Colors.white,
      border: Border.all(
        color: mine ? const Color(0xfff1dfb8) : const Color(0xffe2e8f0),
      ),
    ),
    child: Wrap(
      spacing: 10,
      runSpacing: 3,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Text(
          '${d['text'] ?? ''}',
          style: const TextStyle(
            fontFamily: PostTypeStyle.family,
            fontSize: 15,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: Color(0xff0f172a),
          ),
        ),
        Wrap(
          spacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (d['editedAt'] is Timestamp) const Text('Edited', style: meta),
            if (clock.isNotEmpty) Text(clock, style: meta),
            if (mine)
              Icon(
                pending
                    ? Icons.schedule
                    : seen
                    ? Icons.done_all
                    : Icons.done,
                color: seen ? blue : muted,
                size: 16,
                semanticLabel: pending
                    ? 'Sending'
                    : seen
                    ? 'Read'
                    : 'Sent',
              ),
          ],
        ),
      ],
    ),
  );
  final actions = ReplyMenu(
    user: user,
    ref: doc.reference,
    data: d,
    questionOwner: owner && !restricted,
  );
  return Padding(
    padding: EdgeInsets.only(top: above ? 5 : 12),
    child: Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .80,
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Builder(
              builder: (anchor) => GestureDetector(
                onLongPress: pending || doc.metadata.hasPendingWrites
                    ? null
                    : () => _openBubbleMenu(
                        anchor,
                        message,
                        actions,
                        radius,
                        mine,
                      ),
                child: message,
              ),
            ),
            if (i == lastRead)
              const Padding(
                padding: EdgeInsets.only(top: 3, right: 5),
                child: Text(
                  'Seen',
                  style: TextStyle(
                    fontFamily: PostTypeStyle.family,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: blue,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _openBubbleMenu(
  BuildContext anchor,
  Widget message,
  ReplyMenu actions,
  BorderRadius radius,
  bool mine,
) async {
  final box = anchor.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return;
  final point = box.localToGlobal(Offset.zero);
  final size = box.size;
  final items = <(String, String, IconData)>[
    if (actions.canEdit) ('edit', 'Edit', Icons.edit_outlined),
    if (actions.canUnsend) ('unsend', 'Unsend', Icons.undo_rounded),
    if (actions.canDelete) ('delete', 'Delete for me', Icons.delete_outline),
    if (!mine) ('report', 'Report', Icons.flag_outlined),
    if (!mine && actions.data['uid'] is String) ('block', 'Block', Icons.block),
  ];
  final result = await showDialog<String>(
    context: anchor,
    useSafeArea: false,
    barrierColor: const Color(0x600b2545),
    builder: (ctx) {
      final screen = MediaQuery.sizeOf(ctx);
      final pad = MediaQuery.paddingOf(ctx);
      final width = math.min(192.0, screen.width - 24);
      final left = (mine ? point.dx + size.width - width : point.dx)
          .clamp(12.0, screen.width - width - 12)
          .toDouble();
      final above = point.dy - pad.top - 12;
      final below = screen.height - pad.bottom - point.dy - size.height - 12;
      final openBelow = below >= items.length * 54 || below >= above;
      final menu = Material(
        color: Colors.white,
        elevation: 6,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in items) ...[
                if (item != items.first)
                  const Divider(height: 1, color: Color(0xffe2e8f0)),
                InkWell(
                  onTap: () => Navigator.of(ctx).pop(item.$1),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          item.$3,
                          size: 21,
                          color: item.$1 == 'delete'
                              ? Colors.red.shade700
                              : brand,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.$2,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: item.$1 == 'delete'
                                  ? Colors.red.shade700
                                  : brand,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
      if (math.max(above, below) < items.length * 54) {
        return Center(
          child: SizedBox(width: width, child: menu),
        );
      }
      return Stack(
        children: [
          Positioned(
            left: point.dx,
            top: point.dy,
            width: size.width,
            height: size.height,
            child: IgnorePointer(
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  foregroundDecoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: gold, width: 1.5),
                  ),
                  child: message,
                ),
              ),
            ),
          ),
          Positioned(
            left: left,
            width: width,
            top: openBelow ? point.dy + size.height + 7 : null,
            bottom: openBelow ? null : screen.height - point.dy + 7,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: openBelow ? below : above),
              child: menu,
            ),
          ),
        ],
      );
    },
  );
  if (result != null &&
      anchor.mounted &&
      FirebaseAuth.instance.currentUser?.uid == actions.user.uid) {
    await actions.action(anchor, result);
  }
}
