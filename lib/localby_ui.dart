part of 'main.dart';

const _fieldStyle = TextStyle(fontFamily: PostTypeStyle.family,
  color: brand,
  fontSize: 16,
  fontWeight: FontWeight.w700,
);

// The location button and all post dropdowns share one label and line box.
const _postChoiceStyle = TextStyle(
  fontFamily: PostTypeStyle.family,
  color: brand,
  fontSize: 16,
  fontWeight: FontWeight.w600,
  height: 22 / 16,
  letterSpacing: 0,
);
const _postChoicePadding = EdgeInsets.symmetric(horizontal: 14);

double _postChoiceHeight(BuildContext context) =>
    math.max(50.0, MediaQuery.textScalerOf(context).scale(16) * 22 / 16 + 14);

class _PostChoiceLabel extends StatelessWidget {
  const _PostChoiceLabel(this.icon, this.label, {required this.selected});

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? brand : _goldInk;
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: _postChoiceStyle.copyWith(color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

const _feedTop = Color(0xFF030811);

class _FeedDividerGlow extends CustomPainter {
  const _FeedDividerGlow();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 2, 13);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 2, 1),
      Paint()..shader = ui.Gradient.radial(
        const Offset(1, 0), 1,
        const [Color(0x66FFDA72), Color(0x26FFCB45), Color(0x00FFCB45)],
        const [0, .35, 1],
      ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FeedDividerGlow oldDelegate) => false;
}

class _HomeGoldBorder extends CustomPainter {
  const _HomeGoldBorder(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const width = 1.2;
    final outline = RRect.fromRectAndRadius(
      Offset.zero & size, Radius.circular(radius),
    ).deflate(width / 2);

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = _panelGold.withAlpha(50)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.6);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [_panelGold, Color(0xFFFFE89D), Color(0xFFFFCA4B), _panelGold],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(outline, glow);
    canvas.drawRRect(outline, rim);
  }

  @override
  bool shouldRepaint(_HomeGoldBorder oldDelegate) => radius != oldDelegate.radius;
}

class _HomeTargetPin extends CustomPainter {
  const _HomeTargetPin();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = _panelGold
      ..style = PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = 1.7;
    const center = Offset(12, 12);
    canvas.drawCircle(center, 8.3, stroke);
    canvas.drawLine(const Offset(1, 12), const Offset(4.7, 12), stroke);
    canvas.drawLine(const Offset(19.3, 12), const Offset(23, 12), stroke);
    canvas.drawLine(const Offset(12, 1), const Offset(12, 4.7), stroke);
    canvas.drawLine(const Offset(12, 19.3), const Offset(12, 23), stroke);
    final pin = ui.Path()
      ..fillType = ui.PathFillType.evenOdd
      ..moveTo(12, 17.8)
      ..cubicTo(11, 16.5, 8, 13.3, 8, 10.7)
      ..arcToPoint(const Offset(16, 10.7), radius: const Radius.circular(4))
      ..cubicTo(16, 13.3, 13, 16.5, 12, 17.8)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(12, 10.7), radius: 1.45));
    canvas.drawPath(pin, Paint()..color = _panelGold);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HomeTargetPin oldDelegate) => false;
}

class _BrandFrame extends StatelessWidget {
  const _BrandFrame({
    required this.user,
    required this.avatar,
    required this.onProfile,
    required this.child,
  });
  final User user;
  final int avatar;
  final VoidCallback onProfile;
  final Widget child;

  Widget _notifications(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: IconButton(
      tooltip: 'Notifications',
      padding: EdgeInsets.zero,
      icon: Transform.translate(
        offset: const Offset(-5.0, 0),
        child: _UnreadAlertIcon(uid: user.uid, selected: false),
      ),
      onPressed: () => communityOpen(context, CommunityNotifications(user: user)),
    ),
  );

  Widget _preferences(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: IconButton(
      tooltip: 'Notification preferences',
      icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 24),
      onPressed: () => communityOpen(context, PushSettingsPage(user: user)),
    ),
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: _feedTop,
    ),
    child: ColoredBox(
      color: _feedTop,
      child: SafeArea(
        child: Column(
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_feedTop, Color(0xFF071322), Color(0xFF020610)],
                ),
              ),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.06, -1.18),
                    radius: 1.95,
                    colors: [
                      Color(0xFF365775),
                      Color(0x85294664),
                      Color(0x00294664),
                    ],
                    stops: [0, 0.38, 1],
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 7, 12, 8),
                      child: Row(
                        children: [
                          const Expanded(child: LocalbyBrand()),
                          _preferences(context),
                          _notifications(context),
                          InkWell(
                            onTap: onProfile,
                            customBorder: const CircleBorder(),
                            child: Semantics(
                              label: 'My profile',
                              button: true,
                              child: SizedBox.square(
                                dimension: 48,
                                child: Center(
                                  child: CircleAvatar(
                                    backgroundColor: Colors.white,
                                    radius: 22,
                                    child: LocalAvatar(index: avatar, radius: 20),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 1.0,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0x00FFB800), Color(0xBFFFC95D),
                            Color(0xFFFFD879), Color(0xFFFFF3B4),
                            Color(0xFFFFD879), Color(0xBFFFC95D),
                            Color(0x00FFB800),
                          ],
                          stops: [0, .16, .43, .5, .57, .84, 1],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ColoredBox(
                color: Colors.white,
                child: SizedBox.expand(child: child),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DividerFade extends StatelessWidget {
  const _DividerFade(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    height: color == gold ? 1.5 : 1,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [color.withAlpha(0), color, color, color.withAlpha(0)],
        stops: const [0, .28, .72, 1],
      ),
    ),
  );
}

Color _postFill(bool selected) =>
    selected ? const Color(0xffedf6ff) : _lightGold;

BorderSide _postBorder(bool selected) => BorderSide(
  color: selected ? const Color(0xff769cbe) : _borderGold,
  width: 1.3,
);

class _PostIndicator extends StatelessWidget {
  const _PostIndicator({required this.selected});
  final bool selected;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (selected) ...[
        const CircleAvatar(radius: 9.5, backgroundColor: Color(0xff165885),
          child: Icon(Icons.check_rounded, color: Colors.white, size: 15)),
        const SizedBox(width: 9),
      ],
      Icon(Icons.expand_more, size: 24, color: selected ? brand : _goldInk),
    ],
  );
}

class _PostDropdown extends StatelessWidget {
  const _PostDropdown({
    required this.value,
    required this.hint,
    required this.items,
    required this.icon,
    required this.onChange,
  });
  final String value, hint;
  final List<String> items;
  final IconData icon;
  final ValueChanged<String>? onChange;
  @override
  Widget build(BuildContext context) {
    final selected = value.isNotEmpty;
    final height = _postChoiceHeight(context);
    return Material(
      color: _postFill(selected),
      shape: RoundedRectangleBorder(
        side: _postBorder(selected),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          padding: _postChoicePadding,
          itemHeight: height,
          isExpanded: true,
          value: selected ? value : null,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14),
          style: _postChoiceStyle,
          icon: _PostIndicator(selected: selected),
          hint: _PostChoiceLabel(icon, hint, selected: false),
          selectedItemBuilder: (_) => [
            for (final v in items) _PostChoiceLabel(icon, v, selected: true),
          ],
          items: [
            for (final v in items)
              DropdownMenuItem(
                value: v,
                child: Row(
                  children: [
                    if (postTypes.contains(v)) ...[
                      Icon(categoryIcon(v), color: brand, size: 22),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(v, style: _postChoiceStyle, maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: onChange == null
              ? null
              : (v) {
                  if (v != null) onChange!(v);
                },
        ),
      ),
    );
  }
}

const postExamples = <String, List<String>>{
  'Local Help': [
    'Does anyone travel to the bus stand daily for work? We could ride together and split the fuel costs.',
    'Has anyone seen my lost keys?',
    'Is there any parking space available nearby?',
    'Where can I donate old clothes nearby?',
  ],
  'Services': [
    'Can anyone recommend a plumber for a leaking tap?',
    'I need an electrician to repair a ceiling fan.',
    'Does anyone know a cook available in the mornings?',
  ],
  letsGo: [
    'Anyone up for badminton this Sunday?',
    'Who wants to join a morning walk at the park?',
    'Looking for a cycling group for weekend rides.',
  ],
  learnTeach: [
    'Can someone teach me basic guitar chords?',
    'I can help beginners practise spoken English.',
    'Looking for a study partner for maths.',
  ],
};

const _postInputStyle = TextStyle(fontFamily: PostTypeStyle.family, fontSize: 16, height: 1.4, color: _ink);

class PostEditor extends StatelessWidget {
  final bool selectionsReady;
  final bool fill;
  final bool writing;
  const PostEditor({this.selectionsReady=true, this.fill=false, this.writing=false,
    super.key,
    required this.area,
    required this.category,
    required this.controller,
    required this.focus,
    required this.limit,
    required this.busy,
  });
  final Area? area;
  final String category;
  final TextEditingController controller;
  final FocusNode focus;
  final int limit;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    Widget stretch(Widget child) => fill ? Expanded(child: child) : child;
    final unlocked = area != null && postTypes.contains(category) && selectionsReady;
    const headingColor = Color(0xff60768c);
    const exampleStyle = TextStyle(fontFamily: PostTypeStyle.family,
      color: Color(0xff9098a2),
      fontSize: 13,
      height: 1.42,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              unlocked
                  ? Icons.check_circle_outline
                  : Icons.warning_amber_rounded,
              color: unlocked ? const Color(0xff165885) : amberInk,
              size: 19,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                unlocked
                    ? 'You can start writing now.'
                    : 'Complete all selections to start writing.',
                style: TextStyle(
                  fontFamily: PostTypeStyle.family,
                  color: unlocked ? brand : const Color(0xFF081B29),
                  fontSize: unlocked ? 12.5 : 14,
                  height: 1.35,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        stretch(Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(
            color: unlocked ? Colors.white : const Color(0xfff8fafd),
            border: Border.all(color: unlocked ? brand : const Color(0xffa5b8cc), width: 1.2),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stretch(ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, v, field) => Column(
                  children: [
                    stretch(Stack(
                      fit: StackFit.passthrough,
                      children: [
                        // The field stays mounted at the first line. The empty
                        // state never intercepts taps, selection or cursor drags.
                        SizedBox(width: double.infinity, child: field),
                        if (v.text.isEmpty)
                          IgnorePointer(
                            child: SingleChildScrollView(
                              primary: false,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Flexible(child: Text('Write your post....',
                                      style: _postInputStyle.copyWith(
                                        color: headingColor, fontWeight: FontWeight.w600))),
                                    if (!unlocked)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 6),
                                        child: Icon(Icons.lock_outline, size: 16,
                                          color: Color(0xFF8293A7)),
                                      ),
                                  ]),
                                  if (!writing) ...[
                                    const SizedBox(height: 10),
                                    const _DividerFade(Color(0xFFC6CFD8)),
                                    const SizedBox(height: 9),
                                    Text('Examples', style: exampleStyle.copyWith(
                                      fontWeight: FontWeight.w700)),
                                    for (final line in postExamples[category] ??
                                        postExamples['Local Help']!)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('•  ', style: exampleStyle),
                                            Expanded(child: Text(line, style: exampleStyle)),
                                          ],
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                      ],
                    )),
                    if (unlocked)
                      _PostAiBar(
                        key: ValueKey((controller, category, area?.key)),
                        writer: _writePost,
                        controller: controller,
                        text: v.text,
                        category: category,
                        focus: focus,
                        limit: limit,
                        busy: busy,
                      )
                    else
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${v.text.characters.length}/$limit',
                          style: exampleStyle.copyWith(color: _homeSecondary),
                        ),
                      ),
                  ],
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  enabled: unlocked && !busy,
                  expands: fill,
                  minLines: fill ? null : 9,
                  textAlignVertical: TextAlignVertical.top,
                  scrollPadding: const EdgeInsets.all(4),
                  maxLines: null,
                  maxLength: limit,
                  textCapitalization: TextCapitalization.sentences,
                  style: _postInputStyle,
                  decoration: const InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    counterText: '',
                    border: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              )),
            ],
          ),
        )),
      ],
    );
  }
}

CollectionReference<Map<String, dynamic>> _saves(String uid) =>
    FirebaseFirestore.instance
        .collection('localby_saved')
        .doc(uid)
        .collection('items');

class _BookmarkButton extends StatefulWidget {
  const _BookmarkButton({super.key, required this.uid, required this.post});
  final String uid;
  final DocumentReference<Map<String, dynamic>> post;
  @override
  State<_BookmarkButton> createState() => _BookmarkButtonState();
}

class _BookmarkButtonState extends State<_BookmarkButton> {
  late final ref = _saves(widget.uid).doc(widget.post.id);
  late final stream = ref.snapshots();
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: stream,
    builder: (_, snap) {
      final saved = snap.data?.exists == true;
      return IconButton(
        tooltip: saved ? 'Unsave post' : 'Save post',
        constraints: const BoxConstraints.tightFor(width: 42, height: 42),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: CustomPaint(size: const Size.square(20), painter: PostGlyph(saved: saved)),
        onPressed: () async {
          try {
            if (snap.hasError) throw snap.error!;
            if (!snap.hasData) return;
            if (saved) {
              await ref.delete();
            } else {
              await ref.set({
                'area': widget.post.parent.parent!.id,
                'savedAt': FieldValue.serverTimestamp(),
              });
            }
          } catch (e) {
            if (context.mounted) message(context, errorText(e));
          }
        },
      );
    },
  );
}

const _savedHeading=TextStyle(fontFamily:PostTypeStyle.family,fontSize:20,
  height:1.3,fontWeight:FontWeight.w600,color:Color(0xff0b2545));

const _postListHeading = TextStyle(fontFamily: PostTypeStyle.family,
    fontSize: 18, height: 1.2, fontWeight: FontWeight.w700, color: brand);
const _postTitleInsets = EdgeInsets.fromLTRB(12, 12, 12, 0);
const _postTitleGap = EdgeInsets.only(bottom: 8);
const _postListInsets = EdgeInsets.symmetric(horizontal: 16);
const _savedListTitle = Padding(
  padding: _postTitleGap,
  child: Padding(padding: _postTitleInsets,
    child: Text('Saved Posts', style: _postListHeading)),
);

class _SavedFeed extends StatefulWidget {
  const _SavedFeed({
    required this.uid,
    required this.blocked,
    required this.card,
  });
  final String uid;
  final Set<String> blocked;
  final Widget Function(
    DocumentReference<Map<String, dynamic>>,
    Map<String, dynamic>,
  )
  card;
  @override
  State<_SavedFeed> createState() => _SavedFeedState();
}

class _SavedFeedState extends State<_SavedFeed> {
  late final stream = _saves(widget.uid)
      .orderBy('savedAt', descending: true)
      .snapshots();
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: stream,
    builder: (_, snapshot) {
      final rows = snapshot.data?.docs ?? [];
      if(snapshot.hasData && !snapshot.hasError && rows.isEmpty){
        return ColoredBox(color:_postBackground,child:Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children:[
          _savedListTitle,
          const Expanded(child:Align(alignment:Alignment(0,-.13),
            child:SingleChildScrollView(padding:EdgeInsets.all(22),child:Column(mainAxisSize:MainAxisSize.min,children:[
              CircleAvatar(radius:40,backgroundColor:_lightGold,
                child:Icon(Icons.bookmark_border_rounded,size:42,color:_goldInk)),
              SizedBox(height:18),
              Text('No saved posts yet',textAlign:TextAlign.center,style:TextStyle(
                fontFamily:PostTypeStyle.family,fontSize:16,height:22/16,fontWeight:FontWeight.w600,color:Color(0xff0b2545))),
              SizedBox(height:7),
              SizedBox(width:260,child:Text('Tap the bookmark on a post to save it here.',textAlign:TextAlign.center,
                style:TextStyle(fontFamily:PostTypeStyle.family,fontSize:14,height:1.48,fontWeight:FontWeight.w400,color:Color(0xff4b5563)))),
            ])))),
        ]));
      }
      return ListView.builder(
        padding: const EdgeInsets.only(bottom: 84),
        itemCount: 1 + math.max(1, rows.length),
        itemBuilder: (_, i) {
          if (i == 0) return _savedListTitle;
          if (snapshot.hasError) return Text(errorText(snapshot.error!));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final row = rows[i - 1];
          final post = FirebaseFirestore.instance
              .collection('lucalby_areas')
              .doc(row.data()['area'] as String)
              .collection('questions')
              .doc(row.id);
          return StreamBuilder(
            key: ValueKey(post.path),
            stream: post.snapshots(),
            builder: (_, doc) {
              if (!doc.hasError && !doc.hasData) {
                return const LinearProgressIndicator();
              }
              final data = doc.data?.data();
              if (data == null ||
                  data['status'] != 'approved' ||
                  widget.blocked.contains(data['uid']) ||
                  data['planClosed'] == true) {
                return ListTile(
                  title: const Text('Post unavailable'),
                  trailing: IconButton(
                    tooltip: 'Unsave post',
                    icon: const CustomPaint(size: Size.square(20), painter: PostGlyph(saved: true)),
                    onPressed: () async {
                      try {
                        await row.reference.delete();
                      } catch (e) {
                        if (context.mounted) message(context, errorText(e));
                      }
                    },
                  ),
                );
              }
              return Padding(padding: _postListInsets, child: widget.card(post, data));
            },
          );
        },
      );
    },
  );
}
