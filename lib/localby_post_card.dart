import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

class LocalbyPostCard extends StatelessWidget {
  const LocalbyPostCard({
    super.key,
    required this.avatar,
    required this.author,
    required this.metadata,
    this.city = '',
    this.postingLocation = '',
    this.collectionLayout = false, this.stripe,
    required this.menu,
    required this.tags,
    required this.body,
    required this.actions,
    this.onProfile,
  });
  final Widget avatar, author, menu, tags, actions;
  final String metadata, body, city, postingLocation;
  final bool collectionLayout;
  final Color? stripe;
  final VoidCallback? onProfile;
  static const navy = PostTypeStyle.navy;
  // The caller supplies the permitted location for each feed.
  String get _locationLabel => postingLocation.isNotEmpty ? postingLocation : city;
  bool get _hasLocationRow => _locationLabel.isNotEmpty;
  static const double _locationGap = 8;

  Widget _header() {
    final portrait = Container(
      width: 42, height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xffffb800), width: 1.5),
      ),
      child: ClipOval(child: avatar),
    );
    return Row(
      children: [
        Expanded(child:ConstrainedBox(constraints:BoxConstraints(minHeight: _hasLocationRow ? 42 : 62),
          child:Row(children:[
        InkWell(onTap:onProfile,customBorder:const CircleBorder(),child:portrait),
        const SizedBox(width: 11),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DefaultTextStyle(style: PostTypeStyle.name, child: author),
            const SizedBox(height: 4),
            PostMetadata(metadata),
          ],
        )),
        ]))),
        SizedBox(width: _hasLocationRow ? 12 : 4),
        IconTheme(data: const IconThemeData(color: navy, size: 20), child: menu),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => stripe != null ? Material(
    color: Colors.white,
    child: Column(children:[
      Container(
        margin:const EdgeInsets.symmetric(horizontal:16,vertical:12),
        padding:const EdgeInsets.only(left:12),
        decoration:BoxDecoration(border:Border(left:BorderSide(width:3,color:stripe!))),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Expanded(child:Wrap(spacing:8,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,
              children:[tags,PostMetadata(metadata)])),menu,
          ]),
          if(postingLocation.isNotEmpty) Row(children:[
            const Icon(Icons.location_on_outlined,size:14,color:PostTypeStyle.muted),
            const SizedBox(width:4),Expanded(child:Text(postingLocation,style:PostTypeStyle.meta)),
          ]),
          const SizedBox(height:8),_FeedBody(body,key:ValueKey(body)),
          const SizedBox(height:8),Align(alignment:Alignment.centerLeft,child:actions),
        ]),
      ),
      const Divider(height:1,color:Color(0xffdce1e7)),
    ]),
  ) : Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xffcbd5e1)),
      ),
      child: Padding(
          padding: EdgeInsets.only(top: _hasLocationRow ? 12 : 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding:const EdgeInsets.only(left:16),child:_header()),
              Padding(padding:const EdgeInsets.symmetric(horizontal:16),
                child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              if (_hasLocationRow)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: _locationGap),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(padding: EdgeInsets.only(top: 1),
                      child: Icon(Icons.location_on_outlined, size: 14, color: PostTypeStyle.muted)),
                    const SizedBox(width: 4),
                    Expanded(child: Text(_locationLabel, style: PostTypeStyle.meta, softWrap: true)),
                  ]),
                )
              else
                const SizedBox(height: 2),
              tags,
              const SizedBox(height: 6),
              const Divider(height: 1, thickness: 1, color: Color(0xffcbd5e1)),
              const SizedBox(height: 12),
              _FeedBody(body, key: ValueKey(body)),
              const SizedBox(height: 12),
              const Divider(height: 1, thickness: 1, color: Color(0xffcbd5e1)),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(heightFactor: 1, child: actions),
              ),
              ])),
            ],
          ),
      ),
  );
}

abstract final class PostTypeStyle {
  static const family = 'LocalbyPostInter';
  static const navy = Color(0xFF0F2942);
  static const muted = Color(0xFF475569);
  static const icon = navy;
  static const gold = Color(0xFFC99700);
  static const name = TextStyle(fontFamily: family, fontSize: 15,
    height: 20 / 15, fontWeight: FontWeight.w600, letterSpacing: 0, color: Colors.black);
  static const meta = TextStyle(fontFamily: family, fontSize: 12,
    height: 16 / 12, fontWeight: FontWeight.w500, letterSpacing: 0, color: muted);
  static const chip = TextStyle(fontFamily: family, fontSize: 12,
    height: 16 / 12, fontWeight: FontWeight.w500, letterSpacing: 0.1,
    color: Color(0xFF254C70));
  static const body = TextStyle(fontFamily: family, fontSize: 15,
    height: 22 / 15, fontWeight: FontWeight.w400, letterSpacing: 0, color: Color(0xFF0F172A));

  // Post cards use Medium at every width. The shared detail style stays Regular.
  static final _cardBody = body.copyWith(fontWeight: FontWeight.w500);
  static TextStyle feedBody(double width) => _cardBody;

  static const action = TextStyle(fontFamily: family, fontSize: 14,
    height: 20 / 14, fontWeight: FontWeight.w500, letterSpacing: 0, color: navy);
}

class PostMetadata extends StatelessWidget {
  const PostMetadata(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Text(label, style: PostTypeStyle.meta);
}

const postOptionsIcon = CustomPaint(size: Size.square(20), painter: PostGlyph());

class PostGlyph extends CustomPainter {
  const PostGlyph({this.saved});
  final bool? saved;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = PostTypeStyle.icon;
    if (saved == null) {
      for (final y in const [3.5, 10.0, 16.5]) {
        canvas.drawCircle(Offset(size.width / 2, y), 1.75, paint);
      }
      return;
    }
    if (saved!) {
      paint.color = PostTypeStyle.gold;
    } else {
      paint..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeWidth = 1.75;
    }
    final path = Path()
      ..moveTo(3.5, 19)
      ..lineTo(3.5, 3)
      ..quadraticBezierTo(3.5, 1, 5.5, 1)
      ..lineTo(14.5, 1)
      ..quadraticBezierTo(16.5, 1, 16.5, 3)
      ..lineTo(16.5, 19)
      ..lineTo(10, 15)
      ..close();
    canvas.drawPath(path, paint);
  }
  @override
  bool shouldRepaint(PostGlyph oldDelegate) => oldDelegate.saved != saved;
}

class _FeedBody extends StatefulWidget {
  const _FeedBody(this.body, {super.key});
  final String body;

  @override
  State<_FeedBody> createState() => _FeedBodyState();
}

class _FeedBodyState extends State<_FeedBody> {
  bool expanded = false;
  final TapGestureRecognizer toggle = TapGestureRecognizer();

  @override
  void initState() {
    super.initState();
    toggle.onTap = () => setState(() => expanded = !expanded);
  }

  @override
  void dispose() {
    toggle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final base = PostTypeStyle.feedBody(box.maxWidth);
    final style = MediaQuery.boldTextOf(context)
        ? base.copyWith(fontWeight: FontWeight.w600)
        : base;
    TextSpan span(String content, [String? link]) => TextSpan(
      style: style,
      text: content,
      children: link == null ? null : [
        TextSpan(
          text: link,
          recognizer: toggle,
          style: style.copyWith(
            color: const Color(0xff1359a4), fontWeight: FontWeight.w600),
        ),
      ],
    );
    final painter = TextPainter(
      textDirection: direction, textScaler: scaler, maxLines: 4,
    );
    bool fits(TextSpan value) {
      painter.text = value;
      painter.layout(maxWidth: box.maxWidth);
      return !painter.didExceedMaxLines;
    }

    // Measure the actual link plus text, preserving emoji and combining marks.
    var visible = span(widget.body);
    if (!fits(visible)) {
      if (expanded) {
        visible = span('${widget.body} ', 'See less');
      } else {
        final chars = widget.body.characters.toList();
        TextSpan preview(int end) =>
            span('${chars.take(end).join().trimRight()}… ', 'See\u00a0more');
        var low = 0;
        var high = chars.length;
        while (low < high) {
          final mid = (low + high + 1) ~/ 2;
          if (fits(preview(mid))) {
            low = mid;
          } else {
            high = mid - 1;
          }
        }
        // Prefer a whole word when the nearest space is close to the cut.
        if (low < chars.length && chars[low].trim().isNotEmpty) {
          for (int i = low - 1; i > 0 && i >= low - 12; i--) {
            if (chars[i].trim().isEmpty) {
              low = i;
              break;
            }
          }
        }
        visible = preview(low);
      }
    }
    painter.dispose();
    return RichText(text: visible, textDirection: direction,
      textScaler: scaler, softWrap: true);
  });
}
