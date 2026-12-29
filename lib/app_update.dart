part of 'main.dart';

class _LocalbyAppUpdatePage extends StatefulWidget {
  const _LocalbyAppUpdatePage();
  @override
  State<_LocalbyAppUpdatePage> createState() => _LocalbyAppUpdatePageState();
}

class _LocalbyAppUpdatePageState extends State<_LocalbyAppUpdatePage> {
  Uri? _download;
  bool _checking = true, _available = false, _opening = false;
  String _installed = '', _latest = '', _description = '';
  String? _error, _downloadStatus;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!mounted) return;
    setState(() {
      _checking = true;
      _available = false;
      _error = null;
      _downloadStatus = null;
      _download = null;
    });
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _installed = info.version;
      });
      final installed = int.tryParse(info.buildNumber);
      if (installed == null ||
          kIsWeb ||
          defaultTargetPlatform != TargetPlatform.android) {
        throw StateError('Unsupported build');
      }
      if (!_releaseConfigured) throw StateError('Updates will be available after the first public release.');
      final result = await _fetchLocalbyUpdate(info.version);
      if (!mounted) return;
      setState(() {
        _latest = result.version;
        _download = result.download;
        _available = result.download != null;
        _description = '';
        _checking = false;
      });
    } catch (error) {
      debugPrint('Localby manual update check failed: $error');
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = error is TimeoutException
            ? 'GitHub request timed out. Please retry.'
            : error is StateError
            ? error.message.toString()
            : error is FormatException
            ? 'Invalid GitHub release version or response.'
            : 'Update check failed: ${error.runtimeType}. Check your connection.';
      });
    }
  }

  Future<void> _open() async {
    final download = _download;
    if (_opening ||
        !_available ||
        _checking ||
        _error != null ||
        download == null) {
      return;
    }
    setState(() {
      _opening = true;
      _downloadStatus = null;
    });
    bool opened = false;
    try {
      opened = await launchUrl(download, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _opening = false;
      _downloadStatus = opened
          ? 'Open the downloaded APK to install the update.'
          : 'Could not open the download. Please try again.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('App Update')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: brand,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Text(
                'LB',
                style: TextStyle(
                  color: gold,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Localby',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _brandTypeface,
              color: brand,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (_installed.isNotEmpty)
            Text(
              'Installed version ${_releaseLabel(_installed)}',
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 30),
          if (_checking) ...[
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 16),
            const Text('Checking for updates...', textAlign: TextAlign.center),
          ] else if (_error != null) ...[
            const Icon(Icons.info_outline, size: 48, color: brand),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _check, child: const Text('Retry')),
          ] else if (_available) ...[
            const Icon(Icons.cloud_download_outlined, size: 52, color: brand),
            const SizedBox(height: 12),
            const Text(
              'New update available',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: brand,
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Latest version: ${_releaseLabel(_latest)}',
              textAlign: TextAlign.center,
            ),
            if (_description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_description, textAlign: TextAlign.center),
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: gold,
                foregroundColor: brand,
              ),
              onPressed: _opening ? null : _open,
              icon: const Icon(Icons.download),
              label: Text(_opening ? 'Opening...' : 'Update Now'),
            ),
            if (_downloadStatus != null)
              Text(_downloadStatus!, textAlign: TextAlign.center),
          ] else ...[
            const Icon(
              Icons.check_circle_outline,
              size: 52,
              color: Color(0xFF258451),
            ),
            const SizedBox(height: 12),
            const Text(
              "You're up to date!",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF258451),
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'You have the latest version of Localby.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: _check, child: const Text('Check Again')),
          ],
        ],
      ),
    ),
  );
}

typedef LocalbyRelease = ({String version, Uri? download});

// Set the account name only after creating your own public Localby repo.
const _githubOwner = String.fromEnvironment('LOCALBY_GITHUB_OWNER', defaultValue: '');
const _releaseRepo = '$_githubOwner/Localby';
bool get _releaseConfigured => RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}$').hasMatch(_githubOwner);
String _releaseLabel(String version) => 'v$version';

String _releaseVersion(String tag) {
  // Support the original short tag as well as normal vX.Y.Z tags.
  if (tag.toLowerCase() == 'v1') return '1.0.0';
  final version = tag.replaceFirst(RegExp(r'^[vV]'), '');
  if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) {
    throw FormatException('Invalid release version');
  }
  return version;
}

Future<Map<String, dynamic>> _githubRelease() async {
  final response = await http
      .get(
        Uri.parse(
          'https://api.github.com/repos/$_releaseRepo/releases/latest',
        ),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'Localby-Android',
          'Cache-Control': 'no-cache',
        },
      )
      .timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) {
    throw StateError('GitHub returned HTTP ${response.statusCode}');
  }
  return jsonDecode(response.body) as Map<String, dynamic>;
}

Future<LocalbyRelease> _fetchLocalbyUpdate(String installedVersion) async {
  if (!_releaseConfigured) return (version: installedVersion, download: null);
  final latest = await _githubRelease();
  return localbyRelease(latest, installedVersion);
}

LocalbyRelease localbyRelease(
  Map<String, dynamic> release,
  String installedVersion,
) {
  if (release['draft'] == true || release['prerelease'] == true) {
    return (version: installedVersion, download: null);
  }
  final tag = release['tag_name'] as String;
  final version = _releaseVersion(tag);
  final newer = _compareVersions(version, installedVersion) > 0;
  if (!newer) {
    return (version: installedVersion, download: null);
  }
  Uri? download;
  final assets = release['assets'] as List<dynamic>;
  for (final name in [
    'Localby.apk',
    'app-release.apk',
    'app-arm64-v8a-release.apk',
  ]) {
    for (final asset in assets) {
      if (asset is! Map ||
          asset['name'] != name ||
          asset['state'] != 'uploaded') {
        continue;
      }
      final url = Uri.tryParse(asset['browser_download_url']?.toString() ?? '');
      if (url != null &&
          url.scheme == 'https' &&
          url.host == 'github.com' && url.userInfo.isEmpty && !url.hasPort && !url.hasQuery && !url.hasFragment &&
          url.path == '/$_releaseRepo/releases/download/$tag/$name') {
        download = name=='Localby.apk' ? Uri.parse(_apkDownload) : url;
        break;
      }
    }
    if (download != null) break;
  }
  if (download == null) throw StateError('New release has no supported APK');

  return (version: version, download: download);
}

int _compareVersions(String a, String b) {
  final pattern = RegExp(r'^\d+\.\d+\.\d+$');
  if (!pattern.hasMatch(a) || !pattern.hasMatch(b)) {
    throw FormatException('Invalid release version');
  }
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

Future<LocalbyRelease> _installedRelease() async {
  final info = await PackageInfo.fromPlatform();
  return _fetchLocalbyUpdate(info.version);
}

class LocalbyUpdateMonitor extends StatefulWidget {
  const LocalbyUpdateMonitor({
    super.key,
    required this.child,
    required this.navigatorKey,
    this.check = _installedRelease,
  });
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final Future<LocalbyRelease> Function() check;
  @override
  State<LocalbyUpdateMonitor> createState() => _LocalbyUpdateMonitorState();
}

class _LocalbyUpdateMonitorState extends State<LocalbyUpdateMonitor>
    with WidgetsBindingObserver {
  static const _reminderKey = 'localby.update.nextPromptUtcMs.v1';
  static const _interval = Duration(hours: 24);
  static const _pollInterval = Duration(minutes: 15);
  Timer? _timer;
  bool _checking = false;
  int? _nextPromptMs;
  int _retryAfterMs = 0;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  Future<void> _readDeadline() async {
    if (_nextPromptMs != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _nextPromptMs = prefs.getInt(_reminderKey) ?? 0;
    } catch (error) {
      debugPrint('Localby reminder read failed: $error');
    }
  }

  Future<void> _remindTomorrow() async {
    final deadline = _nowMs + _interval.inMilliseconds;
    _nextPromptMs = deadline;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setInt(_reminderKey, deadline)) {
        debugPrint('Localby reminder could not be persisted');
      }
    } catch (error) {
      debugPrint('Localby reminder write failed: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  bool get _active =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  void _start() {
    if (!mounted || !_active || _checking) return;
    _schedule(Duration.zero);
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    if (!mounted || !_active) return;
    _timer = Timer(delay, _poll);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _poll() async {
    if (!mounted || _checking || !_active) return;
    _checking = true;
    var nextCheck = _pollInterval;
    try {
      await _readDeadline();
      if (!mounted || !_active) return;
      final now = _nowMs;
      final remaining = (_nextPromptMs ?? 0) - now;
      // Ignore implausible future values if the device clock moved backwards.
      if (remaining > 0 && remaining <= _interval.inMilliseconds) {
        nextCheck = Duration(milliseconds: remaining);
        return;
      }
      if (_retryAfterMs > now) {
        nextCheck = Duration(milliseconds: _retryAfterMs - now);
        return;
      }
      _retryAfterMs = now + const Duration(minutes: 2).inMilliseconds;
      final result = await widget.check();
      if (!mounted || !_active) {
        _retryAfterMs = 0;
        return;
      }
      final target = result.download;
      if (target == null) return;
      final nav = widget.navigatorKey.currentState;
      if (nav == null || !nav.mounted) {
        _retryAfterMs = 0;
        nextCheck = const Duration(seconds: 5);
        return;
      }
      final update = await showDialog<bool>(
        context: nav.context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          icon: const Center(
            child: CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xffffefc4),
              child: Icon(Icons.system_update_rounded, color: brand, size: 30),
            ),
          ),
          title: const Text(
            'Update available',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: brand,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          content: Text(
            'Localby ${_releaseLabel(result.version)} is ready. Download the latest version to get the new features and fixes.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _homeSecondary, fontSize: 15),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: brand,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.download_rounded),
                label: const Text('Update now'),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text(
                  'Later',
                  style: TextStyle(color: brand, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      );
      // Later, Android Back, outside tap and Update now share one deadline.
      // Recheck the installed version before showing another prompt.
      await _remindTomorrow();
      if (update != true || !mounted) return;
      bool opened = false;
      try {
        opened = await launchUrl(target, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!mounted) return;
      pushMessenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            opened
                ? 'Open the downloaded APK to install the update.'
                : 'Download unavailable. Try App Update in My Profile.',
          ),
        ),
      );
    } catch (error) {
      debugPrint('Localby automatic update check failed: $error');
    } finally {
      _checking = false;
      if (mounted && _active) {
        final left = (_nextPromptMs ?? 0) - _nowMs;
        _schedule(left > 0 && left <= _interval.inMilliseconds
            ? Duration(milliseconds: left)
            : nextCheck);
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
