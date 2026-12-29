part of 'main.dart';

bool needsWelcome(bool? pending, String? city, String? area) {
  bool valid(String? s) => s != null && safeNeighborhood(clean(s)) &&
    !s.contains('|') && !{'null','undefined','location not set','unknown'}.contains(clean(s).toLowerCase());
  return pending == true || !valid(city) || !valid(area);
}

final _intent = RegExp(r'^\s*i\s+want\s+to\s+(learn|teach)\b\s*[:–-]?\s*',caseSensitive:false);
String lessonRole(Map<String,dynamic> d) {
  if(d['category']!=learnTeach)return '';
  final verb=_intent.firstMatch('${d['text']}')?.group(1)?.toLowerCase();
  return verb=='learn'?'Learners':verb=='teach'?'Tutors':'';
}
String postBody(Map<String,dynamic> d) {
  final value='${d['text']??''}';
  return lessonRole(d).isEmpty?value:value.replaceFirst(_intent,'');
}
Widget postTags(Map<String,dynamic> d){
  final role=lessonRole(d);
  final tutor=role=='Tutors';
  final subject=d['topic']=='Other'?d['customTopic']??'Other':d['topic'];
  return Wrap(spacing:6,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[
    PostCategoryChip(role.isEmpty?categoryLabel(d['category']):tutor?'Offering Lessons':'Looking for a Tutor',
      role.isEmpty?categoryIcon(categoryLabel(d['category'])):tutor?Icons.co_present_outlined:Icons.menu_book_rounded),
    if(subject is String && subject.isNotEmpty)
      PostCategoryChip(subject,subject=='Instruments'?Icons.music_note_rounded:Icons.label_outline),
    if(d['planClosed']==true)const Text('Closed')
  ]);
}

class PullLock {
  Future<void>? _pending;
  Future<void> run(Future<void> Function() reload) =>
    _pending ??= Future.sync(reload).whenComplete(() => _pending=null);
}
bool _nextWindow(ScrollNotification n) => n.depth==0 && n is ScrollUpdateNotification &&
    n.metrics.axis==Axis.vertical && (n.scrollDelta??0)>0 && n.metrics.extentAfter<220;

int planUnread(Map<String,dynamic>? request,bool owner){
  if(request?['status']!='accepted')return 0;
  final n=request?[owner?'ownerUnread':'memberUnread'];
  return n is int && n>0?n:0;
}
const _postMessageStyle = PostTypeStyle.action;

Widget _unreadLabel(int n, [bool capped = false]) => Text(
  'Message ($n${capped ? '+' : ''})',
  textAlign: TextAlign.end,
  style: _postMessageStyle.copyWith(color: const Color(0xFFC62828)),
);

Widget _chatControl(VoidCallback tap, Widget label) => Expanded(
  child: Align(
    alignment: Alignment.centerRight,
    child: TextButton(
      onPressed: tap,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        padding: EdgeInsets.zero,
      ),
      child: label,
    ),
  ),
);

Widget _planLabel(int unread, {String? ownerLabel, bool capped = false}) {
  if (ownerLabel == null) {
    return unread > 0 ? _unreadLabel(unread, capped) : const _OtherPostMessageLabel();
  }
  // Keep both counts readable when the action row is narrow.
  return Wrap(
    alignment: WrapAlignment.end,
    spacing: 16,
    runSpacing: 6,
    children: [
      if (unread > 0) _unreadLabel(unread, capped),
      PostConversationLabel(ownerLabel),
    ],
  );
}

// Let the visible count determine the width of the action.
class PostConversationLabel extends StatelessWidget {
  const PostConversationLabel(this.label, {super.key});
  static const loading = 'Replies';
  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    textAlign: TextAlign.end,
    style: _postMessageStyle,
  );
}

class PostCategoryChip extends StatelessWidget {
  const PostCategoryChip(this.label, this.icon, {super.key});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: const Color(0xFFE5EEF7),
      borderRadius: BorderRadius.circular(8)),
    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: const Color(0xFF315B80)),
      const SizedBox(width: 5),
      Flexible(child: Text(label, style: PostTypeStyle.chip)),
    ]),
  );
}
