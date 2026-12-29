part of 'main.dart';

final _postCityNames = <String, String>{
  for (final row in _indiaCities) cityKey(row.$1): row.$1,
  'gurugram': 'Gurgaon',
  'jind': 'Jind',
  'rohtak': 'Rohtak',
  'delhi': 'Delhi',
  'new delhi': 'New Delhi',
  'bengaluru': 'Bengaluru',
};
String _postCity(String? areaId) {
  if (areaId == null) return '';
  final p = areaId.indexOf('|');
  if (p <= 0) return '';
  try {
    final city = Uri.decodeComponent(areaId.substring(0, p));
    return _postCityNames[feedCityGroup(city)] ?? '';
  } on FormatException {
    return '';
  } on ArgumentError {
    return '';
  }
}

String _requestState(Map<String, dynamic> d) =>
    d['requestState'] as String? ?? 'accepted'; // pre-1.0.4 chats
const _requestFont = PostTypeStyle.family;
const _smallHint = TextStyle(
  fontFamily: _requestFont,
  fontSize: 12,
  color: Color(0xff475569),
);

class _ChatNotice extends StatelessWidget {
  const _ChatNotice(
    this.heading,
    this.body, {
    this.icon = Icons.schedule,
    this.onClose,
    this.actions,
  });
  final String heading, body;
  final IconData icon;
  final VoidCallback? onClose;
  final Widget? actions;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xfffffbf1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffebc266)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: const Color(0xffffedbd),
                child: Icon(icon, size: 20, color: const Color(0xff9a6000)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heading,
                      style: const TextStyle(
                        fontFamily: _requestFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: brand,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      body,
                      style: const TextStyle(
                        fontFamily: _requestFont,
                        fontSize: 14,
                        height: 1.35,
                        color: Color(0xff334155),
                      ),
                    ),
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Dismiss',
                  icon: const Icon(Icons.close, size: 19),
                ),
            ],
          ),
          if (actions != null) ...[const SizedBox(height: 10), actions!],
        ],
      ),
    ),
  );
}

Widget _warningCard(String reason, VoidCallback close) => _ChatNotice(
  'Message not sent',
  reason,
  icon: Icons.shield_outlined,
  onClose: close,
);

Future<void> _reportAndBlock(
  BuildContext context,
  User user,
  String peer,
  DocumentReference<Map<String, dynamic>> root,
  String target,
) async {
  final reason = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('Report & block'),
            subtitle: Text(
              'Choose a reason to report this chat, decline the request and block this member.',
            ),
          ),
          for (final r in [
            'Abusive language',
            'Harassment or threats',
            'Spam or scam',
            'Private information',
            'Other',
          ])
            ListTile(title: Text(r), onTap: () => Navigator.pop(ctx, r)),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    ),
  );
  if (reason == null || !context.mounted) return;
  final batch = communityDb.batch();
  batch.update(root, {'requestState': 'declined'});
  batch.set(communityDb.collection('localby_reports').doc(), {
    'uid': user.uid,
    'target': target,
    'reason': reason,
    'createdAt': FieldValue.serverTimestamp(),
  });
  batch.set(blocksFor(user.uid).doc(peer), {
    'createdAt': FieldValue.serverTimestamp(),
  });
  await batch.commit();
}

String _warningText(_SafetyError e) => e.message.startsWith('Please remove')
    ? 'Please rephrase your message to keep the chat respectful.'
    : e.message;
Widget _footerFrame(List<Widget> children) => SingleChildScrollView(
  primary: false,
  reverse: true,
  child: Column(mainAxisSize: MainAxisSize.min, children: children),
);
Widget _threadLayout(Widget messages, Widget footer) => LayoutBuilder(
  builder: (context, bounds) => Column(
    children: [
      Expanded(child: messages),
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: bounds.maxHeight * 0.90),
        child: footer,
      ),
    ],
  ),
);
