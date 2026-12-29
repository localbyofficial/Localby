part of 'main.dart';

// A one-off GPS fix. The caller decides whether to confirm it.
Future<Area> _browseGps() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw Exception('Turn on GPS or choose an area manually.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.always &&
      permission != LocationPermission.whileInUse) {
    throw Exception('Allow location access or search an area.');
  }
  final fix = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.best,
      timeLimit: Duration(seconds: 15),
    ),
  );
  if (DateTime.now().difference(fix.timestamp).abs() >
          const Duration(seconds: 30) ||
      !validFix(fix.latitude, fix.longitude, fix.accuracy)) {
    throw Exception(
      'GPS is not accurate enough. Retry or choose a point on the map.',
    );
  }
  final places = await geo.Geocoding()
      .placemarkFromCoordinates(fix.latitude, fix.longitude)
      .timeout(const Duration(seconds: 12));
  final area = bestDetectedNeighborhood(places);
  if (area == null) {
    throw Exception('Could not identify your area. Please search it.');
  }
  return Area(
    area.city,
    area.name,
    point: maps.LatLng(fix.latitude, fix.longitude),
  );
}

class BrowsePostsSheet extends StatefulWidget {
  const BrowsePostsSheet({super.key, required this.current});
  final Area current;

  @override
  State<BrowsePostsSheet> createState() => _BrowsePostsSheetState();
}

class _BrowsePostsSheetState extends State<BrowsePostsSheet> {
  bool busy = false;
  String? error;

  Future<void> pick(Future<Area?> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await action();
      if (mounted && result != null && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, result);
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool cities = false;
  @override
  Widget build(BuildContext context) {
    if (cities) {
      return _CityPicker(
        current: widget.current.city,
        onBack: () => setState(() => cities = false),
      );
    }
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 5,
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
                    'Set your location',
                    style: TextStyle(
                      color: brand,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            for (final item in <(IconData, String, Future<Area?> Function())>[
              (
                Icons.my_location,
                'Use my current location',
                _browseGps,
              ),
              if (android)
                (
                  Icons.map_outlined,
                  'Choose on map',
                  () => Navigator.push<Area>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ConfirmLocationPage(
                        previous: widget.current,
                        forPost: false,
                        forBrowse: true,
                      ),
                    ),
                  ),
                ),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(item.$1, color: brand),
                title: Text(item.$2),
                trailing: const Icon(Icons.chevron_right),
                onTap: busy ? null : () => pick(item.$3),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.apartment_outlined, color: brand),
              title: const Text('Select a city'),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy
                  ? null
                  : () => setState(() {
                      error = null;
                      cities = true;
                    }),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(error!, style: const TextStyle(color: amberInk)),
          ],
        ),
      ),
    );
  }
}

typedef _CityRow = (String, String);
final _indiaCities = _directoryText
    .split('\n')
    .map((row) {
      final fields = row.split('|');
      return (fields.first, fields.last);
    })
    .toList(growable: false);

class _CityPicker extends StatefulWidget {
  const _CityPicker({required this.current, required this.onBack});
  final String current;
  final VoidCallback onBack;
  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  late final List<_CityRow> initial;
  late List<_CityRow> items;
  _CityRow? selected;
  String query = '';
  bool checking = false;
  int revision = 0;
  String? note;
  @override
  void initState() {
    super.initState();
    final priority = [
      cityKey(widget.current),
      'gurugram',
      'delhi',
      'noida',
      'faridabad',
      'jind',
    ];
    final top =
        _indiaCities
            .where((c) => priority.contains(c.$1.toLowerCase()))
            .toList()
          ..sort(
            (a, b) => priority
                .indexOf(a.$1.toLowerCase())
                .compareTo(priority.indexOf(b.$1.toLowerCase())),
          );
    initial = [...top, ..._indiaCities.where((c) => !top.contains(c))];
    items = initial;
  }

  void search(String value) {
    final key = cityKey(value);
    revision++;
    setState(() {
      selected = null;
      query = key;
      checking = false;
      note = null;
      if (key.isEmpty) {
        items = initial;
        return;
      }
      final first = <_CityRow>[], rest = <_CityRow>[];
      for (final c in _indiaCities) {
        final name = c.$1.toLowerCase();
        if (name.startsWith(key)) {
          first.add(c);
        } else if (name.contains(key) || c.$2.toLowerCase().contains(key)) {
          rest.add(c);
        }
      }
      items = [...first, ...rest];
    });
  }

  Future<void> lookup() async {
    final token = ++revision;
    setState(() {
      checking = true;
      note = null;
    });
    try {
      final service = geo.Geocoding();
      final hits = await service
          .locationFromAddress('$query, India')
          .timeout(const Duration(seconds: 8));
      for (final point in hits.take(2)) {
        if (!mounted || revision != token) return;
        final places = await service
            .placemarkFromCoordinates(point.latitude, point.longitude)
            .timeout(const Duration(seconds: 6));
        if (!mounted || revision != token) return;
        for (final place in places) {
          final name = clean(place.locality ?? ''),
              state = clean(place.administrativeArea ?? '');
          if (place.isoCountryCode == 'IN' &&
              state.isNotEmpty &&
              safeNeighborhood(name) &&
              cityKey(name) == query) {
            setState(() => items = [(name, state)]);
            return;
          }
        }
      }
      if (mounted && token == revision) {
        setState(() => note = 'No matching city found. Check spelling.');
      }
    } catch (_) {
      if (mounted && token == revision) {
        setState(() => note = 'City search unavailable. Try again.');
      }
    } finally {
      if (mounted && token == revision) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) widget.onBack();
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: kb),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (_, box) {
              final small = box.maxHeight < 370;
              return SizedBox(
                height: math.min(600.0, box.maxHeight),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    small ? 0 : 12,
                    18,
                    small ? 0 : 14,
                  ),
                  child: Column(
                    children: [
                      if (!small)
                        Container(
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      Row(
                        children: [
                          BackButton(color: brand, onPressed: widget.onBack),
                          const Expanded(
                            child: Text(
                              'Select a city',
                              style: TextStyle(
                                color: brand,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          CloseButton(onPressed: () => Navigator.pop(context)),
                        ],
                      ),
                      TextField(
                        onChanged: search,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: brand,
                          ),
                          hintText: 'Search city',
                          filled: true,
                          fillColor: const Color(0xfff7f9fc),
                          isDense: true,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xffb3c3d5),
                            ),
                          ),
                        ),
                      ),
                      if (!small)
                        Padding(
                          padding: const EdgeInsets.only(top: 15, bottom: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              query.isEmpty
                                  ? 'Suggested cities'
                                  : 'Search results',
                              style: const TextStyle(
                                color: _homeSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: items.isEmpty
                            ? SingleChildScrollView(
                                child: Column(
                                  children: [
                                    Text(note ?? 'No offline matches.'),
                                    if (checking)
                                      const LinearProgressIndicator()
                                    else if (query.length >= 2 && !kIsWeb)
                                      TextButton(
                                        onPressed: lookup,
                                        child: const Text('Search online'),
                                      ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                key: ValueKey(query),
                                itemCount: items.length,
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                itemBuilder: (_, i) {
                                  final c = items[i], active = c == selected;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: Material(
                                      color: active
                                          ? const Color(0xfffff4d6)
                                          : Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        side: BorderSide(
                                          color: active
                                              ? gold
                                              : Colors.transparent,
                                          width: 1.3,
                                        ),
                                      ),
                                      child: ListTile(
                                        selected: active,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                        minLeadingWidth: 22,
                                        dense: true,
                                        leading: Icon(
                                          Icons.location_on_outlined,
                                          color: active ? amberInk : brand,
                                        ),
                                        title: Text(c.$1, style: _fieldStyle),
                                        subtitle: Text(
                                          c.$2,
                                          style: const TextStyle(
                                            color: _homeSecondary,
                                            fontSize: 13,
                                          ),
                                        ),
                                        trailing: Icon(
                                          active
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked,
                                          color: active
                                              ? amberInk
                                              : const Color(0xffa8b8c9),
                                        ),
                                        onTap: () {
                                          FocusScope.of(context).unfocus();
                                          setState(() => selected = c);
                                        },
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      if (!small || selected != null)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: gold,
                              foregroundColor: brand,
                              minimumSize: const Size(0, 50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: selected == null
                                ? null
                                : () => Navigator.pop(
                                    context,
                                    Area(selected!.$1, ''),
                                  ),
                            child: const Text(
                              'View City Posts',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
