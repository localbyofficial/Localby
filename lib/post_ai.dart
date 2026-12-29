part of 'main.dart';

// Public Worker endpoint for this project's workers.dev subdomain.
// The Worker uses an AI binding. No provider keys belong in the APK.
const _writerHost = 'localby-post-ai.localby.workers.dev';
typedef _WriteJob = ({
  String mode,
  String? language,
  String text,
  String category,
});
typedef _Writer = Future<String> Function(_WriteJob);

const _writerOffline =
    'AI is unavailable right now. You can still write and post normally.';
const _writerContact =
    'Remove phone numbers, email addresses and links before using AI.';
final _contactInDraft = RegExp(
  r'(?:\p{N}[\s.()+-]*){9,}|\S+@\S+\.\S+|https?://|\bwww\.',
  caseSensitive: false,
  unicode: true,
);

String _decodeDraft(http.Response response, int limit) {
  final data = jsonDecode(utf8.decode(response.bodyBytes));
  if (data is! Map) throw const _SafetyError(_writerOffline);
  if (response.statusCode != 200) {
    throw _SafetyError(switch (data['code']) {
      'daily' => 'You’ve used all 5 AI requests. Try again after midnight IST.',
      'slow' => 'Please wait a few seconds before trying again.',
      'auth' => 'Sign in again to use AI.',
      'verify' => 'Verify your email to use AI.',
      'restricted' => 'AI is not available for this account.',
      'contact' => _writerContact,
      'unsafe' => 'Please use respectful language for your post.',
      'invalid' => 'Add a short description of what you need.',
      'retry' => 'AI couldn’t create a suitable post. Your draft is unchanged.',
      _ => _writerOffline,
    });
  }
  final text = data['text'];
  if (text is! String ||
      text.trim().length < 5 ||
      text.length > limit ||
      containsAbuse(text) ||
      _contactInDraft.hasMatch(text)) {
    throw const _SafetyError(
      'AI couldn’t create a suitable post. Your draft is unchanged.',
    );
  }
  return text.trim();
}

Future<String> _writePost(_WriteJob job) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const _SafetyError('Sign in to use AI.');
  final token = await user.getIdToken().timeout(const Duration(seconds: 6));
  if (token == null ||
      token.isEmpty ||
      FirebaseAuth.instance.currentUser?.uid != user.uid) {
    throw const _SafetyError('Sign in again to use AI.');
  }
  final client = http.Client();
  try {
    final request = http.Request('POST', Uri.https(_writerHost, '/v1/post'))
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..bodyBytes = utf8.encode(
        jsonEncode({
          'text': job.text,
          'category': job.category,
          'mode': job.mode,
          if (job.language != null) 'language': job.language,
        }),
      );
    final result = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 24));
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw const _SafetyError('Sign in again to use AI.');
    }
    return _decodeDraft(result, job.category == learnTeach ? 480 : 500);
  } finally {
    client.close();
  }
}

typedef _DraftResult = ({_WriteJob job, String text});

class _PostAiBar extends StatefulWidget {
  const _PostAiBar({
    super.key,
    required this.controller,
    required this.text,
    required this.category,
    required this.focus,
    required this.limit,
    required this.busy,
    required this.writer,
  });
  final TextEditingController controller;
  final String text, category;
  final FocusNode focus;
  final int limit;
  final bool busy;
  final _Writer writer;

  @override
  State<_PostAiBar> createState() => _PostAiBarState();
}

class _PostAiBarState extends State<_PostAiBar> {
  TextEditingValue? _original;
  _DraftResult? _last;
  bool _sheetOpen = false;

  @override
  void didUpdateWidget(_PostAiBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Editing an AI suggestion manually starts a fresh draft. Never undo
    // over a user's subsequent edits.
    if (widget.text != _last?.text || widget.category != oldWidget.category) {
      _last = null;
      _original = null;
    }
  }

  void _undo() {
    final previous = _original;
    if (previous == null ||
        widget.busy ||
        _sheetOpen ||
        widget.controller.text != _last?.text) {
      return;
    }
    setState(() {
      _original = null;
      _last = null;
    });
    widget.controller.value = previous.copyWith(composing: TextRange.empty);
  }

  Future<void> _open({bool retry = false}) async {
    if (_sheetOpen || widget.busy) return;
    final existing = widget.controller.value;
    final draft = existing.text.trim();
    if (draft.length < 2) {
      widget.focus.requestFocus();
      message(context, 'Type a few words first, such as “mko maid chaiye”.');
      return;
    }
    if (draft.length > widget.limit ||
        containsAbuse(draft) ||
        _contactInDraft.hasMatch(draft)) {
      message(
        context,
        _contactInDraft.hasMatch(draft)
            ? _writerContact
            : 'Please shorten your draft and use respectful language.',
      );
      return;
    }
    _sheetOpen = true;
    final before = _last;
    final category = widget.category;
    widget.focus.unfocus();
    try {
      final result = await showModalBottomSheet<_DraftResult>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _WriterSheet(
          draft: draft,
          category: category,
          writer: widget.writer,
          previous: before?.job,
          autoRetry: retry,
        ),
      );
      if (result == null ||
          !mounted ||
          widget.busy ||
          widget.category != category ||
          existing.text != widget.controller.text ||
          result.text.length > widget.limit) {
        return;
      }
      setState(() {
        if (!retry || result.job != before?.job) _original = existing;
        _last = result;
      });
      widget.controller.value = TextEditingValue(
        text: result.text,
        selection: TextSelection.collapsed(offset: result.text.length),
      );
    } finally {
      _sheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final generated = _last != null;
    final action = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        textStyle: const TextStyle(
          fontFamily: PostTypeStyle.family,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: Icon(
        generated ? Icons.refresh_rounded : Icons.auto_awesome,
        size: 18,
        color: gold,
      ),
      label: Text(generated ? 'Try again' : 'Write with AI'),
      onPressed: widget.busy ? null : () => _open(retry: generated),
    );
    final counter = Text(
      '${widget.text.characters.length}/${widget.limit}',
      style: const TextStyle(
        fontFamily: PostTypeStyle.family,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: _homeSecondary,
      ),
    );
    final controls = Wrap(
      spacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        action,
        if (generated) ...[
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: brand,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              textStyle: const TextStyle(
                fontFamily: PostTypeStyle.family,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: widget.busy ? null : _undo,
            icon: const Icon(Icons.undo_rounded, size: 17),
            label: const Text('Undo'),
          ),
          IconButton(
            tooltip: 'More AI options',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
            icon: const Icon(Icons.more_horiz, color: brand, size: 22),
            onPressed: widget.busy ? null : () => _open(),
          ),
        ],
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
        const Divider(height: 1, color: Color(0xffd2dce5)),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(child: controls),
            const SizedBox(width: 4),
            counter,
          ],
        ),
      ],
    );
  }
}

class _WriterSheet extends StatefulWidget {
  const _WriterSheet({
    required this.draft,
    required this.category,
    required this.writer,
    required this.previous,
    required this.autoRetry,
  });
  final String draft, category;
  final _Writer writer;
  final _WriteJob? previous;
  final bool autoRetry;
  @override
  State<_WriterSheet> createState() => _WriterSheetState();
}

class _WriterSheetState extends State<_WriterSheet> {
  bool _waiting = false;
  String? _problem;
  @override
  void initState() {
    super.initState();
    if (widget.autoRetry && widget.previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          _run(widget.previous!);
        }
      });
    }
  }

  Future<void> _run(_WriteJob job) async {
    if (_waiting) return;
    setState(() {
      _waiting = true;
      _problem = null;
    });
    try {
      final text = await widget.writer(job);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, (job: job, text: text));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _waiting = false;
        _problem = error is _SafetyError ? error.message : _writerOffline;
      });
    }
  }

  void _request(String mode, [String? language]) => _run((
    mode: mode,
    language: language,
    text: widget.draft,
    category: widget.category,
  ));

  @override
  Widget build(BuildContext context) {
    const note = TextStyle(
      fontFamily: PostTypeStyle.family,
      color: _homeSecondary,
      fontSize: 13,
      height: 1.4,
    );
    const accent = Color(0xff1856bb);
    Widget panel(Widget child) => Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xffb8cde3)),
        borderRadius: BorderRadius.circular(13),
      ),
      child: child,
    );
    Widget option(
      IconData icon,
      String title,
      String detail,
      VoidCallback onTap,
    ) => panel(
      ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        horizontalTitleGap: 12,
        minLeadingWidth: 24,
        leading: Icon(icon, color: accent, size: 24),
        title: Text(
          title,
          style: _postChoiceStyle.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(detail, style: note),
        trailing: const Icon(Icons.chevron_right, color: brand),
        onTap: onTap,
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffd6dee7),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  color: Color(0xffd4a017),
                  size: 23,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Post assistant',
                    style: TextStyle(
                      fontFamily: PostTypeStyle.family,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: brand,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: brand),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(left: 33),
              child: Text('5 AI requests per day', style: note),
            ),
            const SizedBox(height: 8),
            if (_waiting) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.3,
                        color: brand,
                      ),
                    ),
                    SizedBox(width: 14),
                    Flexible(
                      child: Text(
                        'Preparing your draft…',
                        style: _postChoiceStyle,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              if (_problem != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _problem!,
                    style: note.copyWith(
                      color: const Color(0xffa03810),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              option(
                Icons.edit_outlined,
                'Write with AI',
                'Turn a few words into a post',
                () => _request('write'),
              ),
              option(
                Icons.auto_fix_high_rounded,
                'Improve Writing',
                'Polish your draft',
                () => _request('improve'),
              ),
              panel(
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.translate_rounded,
                            color: accent,
                            size: 24,
                          ),
                          SizedBox(width: 10),
                          Flexible(
                            child: Text('Translate', style: _postChoiceStyle),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final lang in const [
                            ('hi', 'Hindi'),
                            ('en', 'English'),
                            ('hinglish', 'Hinglish'),
                          ])
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: brand,
                                textStyle: const TextStyle(
                                  fontFamily: PostTypeStyle.family,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                minimumSize: const Size(50, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                side: const BorderSide(
                                  color: Color(0xffb0c8df),
                                ),
                              ),
                              onPressed: () => _request('translate', lang.$1),
                              child: Text(lang.$2),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              'Only your draft and category go to Cloudflare AI. Check the wording before you post.',
              style: note,
            ),
          ],
        ),
      ),
    );
  }
}
