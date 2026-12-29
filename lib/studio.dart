part of 'main.dart';

// Stable, bounded mixed-radix ID. The only value shared with other members.
const _bases = [171, 6, 8, 8, 8, 8, 8, 15];
bool studioId(int i) => i >= 1000 && i < 504300520;
int studioEncode(List<int> parts) {
  int id = 0;
  for (int i = 7; i >= 0; i--) {
    if (parts[i] < 0 || parts[i] >= _bases[i]) throw RangeError.value(parts[i]);
    id = id * _bases[i] + parts[i];
  }
  return id + 1000;
}

List<int> studioDecode(int id) {
  if (!studioId(id)) return [54, 1, 2, 0, 0, 1, 0, 1];
  int v = id - 1000;
  return [
    for (final base in _bases)
      (() {
        final x = v % base;
        v ~/= base;
        return x;
      })(),
  ];
}

const _tones = [
  [
    0xffdfc6,
    0xffce9f,
    0xf9bb84,
    0xeaa16e,
    0xcd8556,
    0xad6946,
    0x894c34,
    0x653728,
  ],
  [
    0x222032,
    0x101017,
    0x604236,
    0x853f2a,
    0xb57b47,
    0x662945,
    0x444767,
    0x949498,
  ],
  [
    0x30201c,
    0x181719,
    0x56392b,
    0x753c28,
    0x955535,
    0x514342,
    0x686567,
    0xb3afac,
  ],
  [
    0x302626,
    0x153c69,
    0x346461,
    0x8e3245,
    0xc18334,
    0x846596,
    0x607898,
    0xd5d9e1,
  ],
  [
    0x261e20,
    0x986b37,
    0x5c3228,
    0x857b74,
    0x204769,
    0x6d2956,
    0x21695a,
    0x687389,
  ],
  [
    0xffdbbf,
    0x9ddfff,
    0xb9e8d8,
    0xd5c8ff,
    0xffd2e2,
    0xffe198,
    0xc9d4df,
    0xffffff,
    0xffae88,
    0x86bbdf,
    0x609b9b,
    0x8f81c2,
    0xc47389,
    0xdfaa4c,
    0x324e68,
  ],
];
const _toneLabels = [
  'Skin tone',
  'Hair colour',
  'Beard colour',
  'Hoodie',
  'Frame colour',
  'Background',
];
final _portraits = <int, Future<Uint8List>>{};
Future<Uint8List> renderStudioPortrait(int id) async {
  final p = studioDecode(id), a = p.first;
  final data = await rootBundle.load('assets/studio/$a.webp');
  final codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  final src = (await codec.getNextFrame()).image;
  codec.dispose();
  final n = src.width;
  final d = (await src.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
      .asUint8List();
  src.dispose();
  final girl = a >= 162,
      face = a % 27 ~/ 3,
      h = a % 3,
      style = girl ? 0 : a ~/ 27;
  final fresh = !girl && face == 0;
  final cx = fresh
      ? [129, 130, 129][h]
      : girl
      ? [135, 128, 128, 137, 130, 132, 136, 130, 132][a - 162]
      : face >= 3
      ? 127
      : [136, 127, 128, 138, 129, 131, 138, 129, 132][a % 9];
  final cy = fresh
      ? 111
      : face >= 3
      ? [105, 110, 111, 106, 107, 106][face - 3]
      : 102;
  final palette = [
    for (int i = 0; i < 6; i++)
      [
        for (int shift in [16, 8, 0]) (_tones[i][p[i + 2]] >> shift) & 255,
      ],
  ];
  for (int i = 0; i < d.length; i += 4) {
    final r = d[i],
        g = d[i + 1],
        b = d[i + 2],
        x = (i ~/ 4 % n) * 250 / n,
        y = (i ~/ 4 ~/ n) * 250 / n;
    final dist = (x - cx).abs(), dy = y - cy;
    final bg = fresh
        ? ((g - math.max(r, b) - 6) / 92).clamp(0, 1)
        : ((g - r - 12) / 160).clamp(0, 1);
    int tone = -1;
    if (bg > 0) {
      tone = 5;
    } else if (style != 0 &&
        dist < 53 &&
        dy > 19 &&
        dy < (style == 3 ? 133 - dist * dist * .013 : 84) &&
        r < 132 &&
        r - b < 56 &&
        (dy < 72 || b - r < 22)) {
      if (p[4] != 0) tone = 2;
    } else if (b > r + 5 && g < 150) {
      if (y < 178 || girl && dist > 53 && h != 1) {
        if (p[3] != 0) tone = 1;
      } else if (p[5] != 1) {
        tone = 3;
      }
    } else if (r - b > 24 && g > 28 && p[2] != 2) {
      tone = 0;
    }
    if (tone < 0) continue;
    for (int k = 0; k < 3; k++) {
      final t = palette[tone][k], v = d[i + k];
      d[i + k] = (switch (tone) {
        5 => v * (1 - bg) + bg * t,
        0 =>
          v *
              (1 +
                  ((r - b - 24) / 42).clamp(0, 1) *
                      (t / [249, 187, 132][k] - 1)),
        2 => v + ((132 - r) / 68).clamp(0, 1) * (t - 24) * (.21 + g / 88),
        _ => t * (.32 + g / 100) + g * .38,
      }).round().clamp(0, 255);
    }
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(d, n, n, ui.PixelFormat.rgba8888, done.complete);
  final img = await done.future;
  final rec = ui.PictureRecorder();
  final pen = Canvas(rec);
  pen.drawImage(img, Offset.zero, Paint());
  if (p[1] > 0) {
    pen.scale(n / 250);
    pen.translate(cx.toDouble(), cy * .974 + 6.5);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = [0.0, 1.7, 2.6, 3.2, 1.4, 2.0][p[1]]
      ..color = Color(0xff000000 | _tones[4][p[6]]);
    pen.drawPath(
      Path()
        ..moveTo(-5, -3)
        ..quadraticBezierTo(0, -6, 5, -3)
        ..moveTo(-43, -4)
        ..lineTo(-53, -3)
        ..moveTo(43, -4)
        ..lineTo(53, -3),
      stroke,
    );
    for (final dx in [-24.0, 24.0]) {
      final bounds = Rect.fromCenter(
        center: Offset(dx, 1),
        width: 38,
        height: p[1] == 4 ? 20 : 28,
      );
      final lens = Path();
      if (p[1] == 1 || p[1] == 5) {
        lens.addOval(bounds.inflate(1));
      } else {
        lens.addRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(7)),
        );
      }
      pen.drawPath(
        lens,
        Paint()
          ..color = Color(
            p[1] == 3
                ? 0xf9161730
                : p[1] == 5
                ? 0x66b56a32
                : 0x09ffffff,
          ),
      );
      pen.drawPath(lens, stroke);
    }
  }
  final picture = rec.endRecording();
  final out = await picture.toImage(n, n);
  picture.dispose();
  img.dispose();
  final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  return bytes!.buffer.asUint8List();
}

class _Portrait extends StatelessWidget {
  const _Portrait(this.id, this.radius);
  final int id;
  final double radius;
  @override
  Widget build(BuildContext context) {
    if (_portraits.length >= 45 && !_portraits.containsKey(id)) {
      _portraits.remove(_portraits.keys.first);
    }
    return ClipOval(
      child: SizedBox.square(
        dimension: 2 * radius,
        child: FutureBuilder<Uint8List>(
          key: ValueKey(id),
          future: _portraits.putIfAbsent(id, () => renderStudioPortrait(id)),
          builder: (context, s) => s.hasData
              ? Image.memory(s.data!, fit: BoxFit.cover)
              : ColoredBox(
                  color: const Color(0xffffefcf),
                  child: Icon(
                    s.hasError ? Icons.error_outline : Icons.person_outline,
                    color: brand,
                    size: radius,
                  ),
                ),
        ),
      ),
    );
  }
}

class AvatarStudio extends StatefulWidget {
  const AvatarStudio({super.key, required this.initial, this.onDraft});
  final ValueChanged<int>? onDraft;
  final int initial;
  @override
  State<AvatarStudio> createState() => _StudioState();
}

class _StudioState extends State<AvatarStudio> {
  late List<int> p = studioDecode(widget.initial);
  final history = <int>[];
  int tab = 0;
  void edit(int k, int v) => setState(() {
    history.add(studioEncode(p));
    p[k] = v;
    widget.onDraft?.call(studioEncode(p));
  });
  Widget colours(int k) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 5),
        child: Text(
          _toneLabels[k - 2],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      Wrap(
        children: [
          for (int i = 0; i < _bases[k]; i++)
            IconButton(
              tooltip: '${_toneLabels[k - 2]} ${i + 1}',
              onPressed: () => edit(k, i),
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: Color(0xff000000 | _tones[k - 2][i]),
                child: p[k] == i
                    ? const CircleAvatar(
                        radius: 10,
                        backgroundColor: brand,
                        child: Icon(Icons.check, size: 14, color: Colors.white),
                      )
                    : null,
              ),
            ),
        ],
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final a = p[0], girl = a >= 162, face = a % 27 ~/ 3, h = a % 3;
    final options = [
      [
        'Oval',
        'Round',
        'Defined',
        if (!girl) ...[
          'Oblong',
          'Heart',
          'Diamond',
          'Square',
          'Triangle',
          'Soft',
        ],
      ],
      girl ? ['Waves', 'Bun', 'Bob'] : ['Wavy', 'Short', 'Curly'],
      [
        'Clean shave',
        'Stubble',
        'Short beard',
        'Full beard',
        'Goatee',
        'Moustache',
      ],
      ['None', 'Round', 'Rectangle', 'Sunglasses', 'Slim', 'Tinted'],
      <String>[],
    ][tab];
    int value(int j) => switch (tab) {
      0 => a - face * 3 + j * 3,
      1 => a - h + j,
      2 => a % 27 + 27 * j,
      _ => j,
    };
    final k = tab == 3 ? 1 : 0;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Scroll the preview and options together on short screens.
            // Save stays outside the scroll view, reachable on every tab.
            Expanded(
              child: ListView(
                key: ValueKey(tab),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          IconButton(
                            tooltip: 'Undo',
                            color: brand,
                            disabledColor: Colors.black26,
                            onPressed: history.isEmpty
                                ? null
                                : () => setState(() {
                                    tab = 0;
                                    p = studioDecode(history.removeLast());
                                    widget.onDraft?.call(studioEncode(p));
                                  }),
                            icon: const Icon(Icons.undo),
                          ),
                          CircleAvatar(
                            radius: math.min(
                              102.0,
                              math.min(
                                MediaQuery.sizeOf(context).height * .106,
                                MediaQuery.sizeOf(context).width * .24,
                              ),
                            ),
                            backgroundColor: gold,
                            child: _Portrait(
                              studioEncode(p),
                              math.min(
                                    102.0,
                                    math.min(
                                      MediaQuery.sizeOf(context).height * .106,
                                      MediaQuery.sizeOf(context).width * .24,
                                    ),
                                  ) -
                                  3,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Shuffle',
                            color: amberInk,
                            onPressed: () => edit(
                              0,
                              girl
                                  ? 162 + math.Random().nextInt(9)
                                  : math.Random().nextInt(162),
                            ),
                            icon: const Icon(Icons.shuffle),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (int i = 0; i < 5; i++)
                        if (i != 2 || !girl)
                          Expanded(
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: i == tab
                                    ? const Color(0xffffedbf)
                                    : null,
                              ),
                              onPressed: () => setState(() => tab = i),
                              child: Text(
                                ['Face', 'Hair', 'Beard', 'Specs', 'Colours'][i],
                                style: const TextStyle(fontSize: 12, color: brand),
                              ),
                            ),
                          ),
                    ],
                  ),
                  if (tab == 0)
                    Center(
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (int i = 0; i < 2; i++)
                            ChoiceChip(
                              label: Text(i == 0 ? 'Male' : 'Female'),
                              selected: girl == (i == 1),
                              onSelected: (_) => edit(
                                0,
                                i == 1
                                    ? 162 + a % 9
                                    : girl
                                    ? a % 9
                                    : a,
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (tab < 4)
                    LayoutBuilder(
                      builder: (context, size) => Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (int j = 0; j < options.length; j++)
                            SizedBox(
                              width: (size.maxWidth - 13) / 3,
                              child: Material(
                                color: p[k] == value(j)
                                    ? const Color(0xffffedbf)
                                    : canvas,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  onTap: () => edit(k, value(j)),
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: Column(
                                      children: [
                                        _Portrait(
                                          studioEncode([...p]..[k] = value(j)),
                                          32,
                                        ),
                                        Text(
                                          options[j],
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (tab == 4) ...[
                    colours(7),
                    colours(5),
                  ] else if (tab < 2 ||
                      tab == 2 && a >= 27 ||
                      tab == 3 && p[1] > 0)
                    colours(tab + 2),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => Navigator.pop(context, studioEncode(p)),
                  icon: const Icon(Icons.check, color: gold),
                  label: const Text('Save Avatar'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
