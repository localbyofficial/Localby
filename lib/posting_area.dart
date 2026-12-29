part of 'main.dart';

class PostingAreaSheet extends StatefulWidget {
  const PostingAreaSheet({
    super.key,
    this.current,
    this.hint,
    this.locate = _browseGps,
  });
  final Area? current, hint;
  final Future<Area> Function() locate;
  @override
  State<PostingAreaSheet> createState() => _PostingAreaSheetState();
}

class _PostingAreaSheetState extends State<PostingAreaSheet> {
  late Area? candidate = widget.current;
  bool busy = false;
  String? issue;

  Future<void> pick(bool gps) async {
    if (busy) return;
    setState(() {
      busy = true;
      issue = null;
      candidate = null;
    });
    try {
      if (!gps && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final picked = await Navigator.push<Area>(
          context,
          MaterialPageRoute(
            builder: (_) => NeighborhoodMapPicker(
              previous: candidate ?? widget.hint,
              forPost: true,
            ),
          ),
        );
        if (mounted && picked != null) Navigator.pop(context, picked);
        return;
      }
      final area = gps
          ? await widget.locate()
          : await Navigator.push<Area>(
              context,
              MaterialPageRoute(
                builder: (_) => LocationSearchPage(
                  initial: candidate ?? widget.hint,
                  showPrevious: false,
                  title: 'Search posting area',
                  forPost: true,
                  note: 'Enter a sector or locality and its city. Avoid exact home addresses.',
                ),
              ),
            );
      if (!mounted || area == null) return;
      if (area.city.trim().isEmpty || area.name.trim().isEmpty) {
        setState(() => issue = 'Choose a locality and city.');
        return;
      }
      setState(() => candidate = area);
    } catch (e) {
      if (mounted) setState(() => issue = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _option(bool gps) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: CircleAvatar(
      radius: 19,
      backgroundColor: gps ? const Color(0xFFFFF3D6) : const Color(0xFFEAF2FA),
      child: Icon(
        gps ? Icons.my_location : Icons.location_on_outlined,
        color: gps ? amberInk : brand,
        size: 21,
      ),
    ),
    title: Text(
      gps ? 'Use current location' : 'Post in another area',
      style: _postChoiceStyle,
    ),
    subtitle: Text(
      gps ? 'Find my area with GPS' : 'Search or choose a point on the map',
      style: const TextStyle(fontSize: 12, color: _muted),
    ),
    trailing: const Icon(Icons.chevron_right, color: brand),
    onTap: busy ? null : () => pick(gps),
  );

  @override
  Widget build(BuildContext context) {
    final area = candidate;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Choose posting area',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: brand,
                      fontSize: 19,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Text(
              'Your post shares an approximate area, not your exact pin.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            _option(true),
            const Divider(height: 1),
            _option(false),
            if (busy) const LinearProgressIndicator(minHeight: 2),
            if (issue != null)
              Text(issue!, style: const TextStyle(color: amberInk)),
            if (area != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4D9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_on, color: amberInk, size: 20),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        area.label,
                        style: _postChoiceStyle,
                      ),
                    ),
                    const Icon(Icons.check, color: amberInk),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand, textStyle: _postChoiceStyle),
              onPressed:
                  busy ||
                      area == null ||
                      area.name.trim().isEmpty ||
                      area.city.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, area),
              child: const Text('Confirm area'),
            ),
          ],
        ),
      ),
    );
  }
}

bool canSubmitPost(Area? area, String text, int limit) =>
    area != null &&
    area.name.trim().isNotEmpty &&
    area.city.trim().isNotEmpty &&
    text.trim().length >= 5 &&
    text.trim().length <= limit;
