part of 'main.dart';

// Android map-first picker. Exact coordinates stay in memory only.
class NeighborhoodMapPicker extends StatefulWidget {
  const NeighborhoodMapPicker({
    super.key,
    this.previous,
    required this.forPost,
    this.forBrowse = false,
  });
  final bool forBrowse;
  final Area? previous;
  final bool forPost;
  @override
  State<NeighborhoodMapPicker> createState() => _NeighborhoodMapPickerState();
}

class _NeighborhoodMapPickerState extends State<NeighborhoodMapPicker> {
  maps.GoogleMapController? controller;
  maps.LatLng? pin;
  Area? selected;
  bool locating = false;
  bool _modeChosen = false;
  bool resolving = false;
  String? note;
  int generation = 0;
  double? gpsAccuracy;
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _searchVersion = 0;
  bool _searchOpen = false;
  bool _searchBusy = false;
  bool _choosing = false;
  String? _searchError;
  List<_LocationPrediction> _suggestions = [];
  final Map<String, List<Area>> _catalogCache = {};
  bool _citySelection = false;
  static const _cities = <String, (String, double, double)>{
    'jind': ('Jind', 29.3158, 76.3150),
    'rohtak': ('Rohtak', 28.8955, 76.6066),
    'gurugram': ('Gurugram', 28.4595, 77.0266),
    'ambala': ('Ambala', 30.3782, 76.7767),
    'panipat': ('Panipat', 29.3909, 76.9635),
    'hisar': ('Hisar', 29.1492, 75.7217),
    'delhi': ('Delhi', 28.6139, 77.2090),
    'chandigarh': ('Chandigarh', 30.7333, 76.7794),
    'sonipat': ('Sonipat', 28.9931, 77.0151),
    'karnal': ('Karnal', 29.6857, 76.9905),
    'faridabad': ('Faridabad', 28.4089, 77.3178),
  };

  @override
  void initState() {
    super.initState();
    // Open the map with no selection. Only explicit GPS taps request a fix.
    _modeChosen = widget.forPost || widget.forBrowse;
  }

  @override
  void dispose() {
    generation++;
    _searchVersion++;
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    controller?.dispose();
    super.dispose();
  }

  bool active(int id) => mounted && generation == id;

  Future<void> centerOn(maps.LatLng point, {double zoom = 17}) async {
    try {
      await controller?.animateCamera(
        maps.CameraUpdate.newLatLngZoom(point, zoom),
      );
    } catch (_) {
      // The camera may no longer exist if the route was closed.
    }
  }

  Future<void> currentLocation() async {
    if (locating) return;
    final id = ++generation;
    setState(() {
      locating = true;
      resolving = false;
      selected = null;
      pin = null;
      gpsAccuracy = null;
      note = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception(
          'Turn on phone location or tap the map to choose an area.',
        );
      }
      if (!active(id)) return;
      var permission = await Geolocator.checkPermission();
      if (!active(id)) return;
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!active(id)) return;
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw Exception(
          'GPS permission unavailable. Choose a point on the map instead.',
        );
      }
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!active(id)) return;
      if (DateTime.now().difference(fix.timestamp).abs() >
              const Duration(seconds: 30) ||
          !validFix(fix.latitude, fix.longitude, fix.accuracy)) {
        throw Exception(
          'No fresh GPS fix. Tap the location icon to retry or choose on the map.',
        );
      }
      final point = maps.LatLng(fix.latitude, fix.longitude);
      await selectPoint(point, recenter: true, accuracy: fix.accuracy);
    } catch (_) {
      if (!active(id)) return;
      setState(() {
        locating = false;
        note =
            'GPS unavailable or inaccurate. Retry or set the pin on the map.';
      });
      // A previous area is only a camera hint, not a selection or confirmation.
      final previous = widget.previous;
      if (previous != null) {
        try {
          final results = await geo.Geocoding()
              .locationFromAddress('${previous.label}, India')
              .timeout(const Duration(seconds: 8));
          if (active(id) && results.isNotEmpty) {
            await centerOn(
              maps.LatLng(results.first.latitude, results.first.longitude),
            );
          }
        } catch (_) {}
      }
    }
  }

  Future<void> selectPoint(
    maps.LatLng point, {
    bool recenter = false,
    double? accuracy,
  }) async {
    final id = ++generation;
    setState(() {
      _citySelection = false;
      locating = false;
      resolving = true;
      pin = point;
      selected = null;
      gpsAccuracy = accuracy;
      note = null;
    });
    if (recenter) unawaited(centerOn(point));
    try {
      final places = await geo.Geocoding()
          .placemarkFromCoordinates(point.latitude, point.longitude)
          .timeout(const Duration(seconds: 15));
      if (!active(id)) return;
      final area = bestDetectedNeighborhood(places);
      setState(() {
        selected = area;
        note = area == null
            ? 'Area not found. Search for your area or tap another point.'
            : null;
      });
    } catch (_) {
      if (active(id)) {
        setState(
          () => note = 'Address lookup failed. Search for your area or tap the map to retry.',
        );
      }
    } finally {
      if (active(id)) setState(() => resolving = false);
    }
  }

  void _closeSearch() {
    _debounce?.cancel();
    _searchVersion++;
    _focus.unfocus();
    _search.clear();
    setState(() {
      _searchOpen = false;
      _searchBusy = false;
      _choosing = false;
      _suggestions = [];
      _searchError = null;
    });
  }

  bool _searchActive(int version) =>
      mounted && _searchOpen && version == _searchVersion;

  String _addressQuery(String text) {
    final city = selected?.city ?? widget.previous?.city;
    final sectorOnly = RegExp(
      r'^sector[\s-]*\d+[a-z]?$',
      caseSensitive: false,
    ).hasMatch(text);
    final lookup = sectorOnly && city != null && city.isNotEmpty
        ? '$text, $city'
        : text;
    return RegExp(r'\bindia\b', caseSensitive: false).hasMatch(lookup)
        ? lookup
        : '$lookup, India';
  }

  List<_LocationPrediction> _localSuggestions(String text) {
    final q = text.toLowerCase().trim();
    if (q.isEmpty) return [];
    final result = <String, _LocationPrediction>{};
    final normalized = cityKey(q);
    if (widget.forBrowse) {
      for (final entry in _cities.entries) {
        if (!entry.key.startsWith(normalized)) continue;
        final c = entry.value;
        result['city:${entry.key}'] = _LocationPrediction(
          c.$1,
          'City · India',
          point: maps.LatLng(c.$2, c.$3),
          city: c.$1,
        );
      }
    }
    for (final area in [selected, widget.previous]) {
      if (area == null || !area.label.toLowerCase().contains(q)) continue;
      result[area.key] = _LocationPrediction(
        area.label,
        'Saved or selected area',
      );
    }
    final city = selected?.city ?? widget.previous?.city;
    final match = RegExp(
      r'^sector[\s-]*(\d+[a-z]?)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (match != null && city != null && city.isNotEmpty) {
      final label = 'Sector ${match.group(1)!.toUpperCase()}, $city';
      if (!result.values.any(
        (x) => x.title.toLowerCase() == label.toLowerCase(),
      )) {
        result[label] = _LocationPrediction(label, 'Search this address');
      }
    }
    return result.values.toList();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final version = ++_searchVersion;
    final text = value.trim();
    setState(() {
      _searchOpen = true;
      _searchBusy = text.length >= 3;
      _suggestions = _localSuggestions(text);
      _searchError = null;
    });
    if (text.length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 1000), () {
      unawaited(_loadSuggestions(text, version));
    });
  }

  // The operating system geocoder is best-effort. No Google Places SDK or API
  // key is used here. Limit calls and ignore stale responses.
  bool _lookupRunning = false;
  Future<void> _loadSuggestions(String text, int version) async {
    if (!_searchActive(version)) return;
    if (_lookupRunning) {
      _debounce = Timer(const Duration(milliseconds: 800), () {
        unawaited(_loadSuggestions(text, version));
      });
      return;
    }
    _lookupRunning = true;
    final results = _localSuggestions(text);
    try {
      final key = cityKey(text);
      if (_cities.containsKey(key)) {
        try {
          final areas = _catalogCache[key] ??=
              (await FirebaseFirestore.instance
                      .collection('localby_area_catalog')
                      .where('city', isEqualTo: key)
                      .limit(40)
                      .get()
                      .timeout(const Duration(seconds: 5)))
                  .docs
                  .map((d) => d.data())
                  .where((d) => d['city'] is String && d['area'] is String)
                  .map((d) => Area(d['city'] as String, d['area'] as String))
                  .toList();
          for (final a in areas.take(4)) {
            results.add(_LocationPrediction(a.label, 'Registered area'));
          }
        } catch (_) {}
        return;
      }
      final points = await geo.Geocoding()
          .locationFromAddress(_addressQuery(text))
          .timeout(const Duration(seconds: 10));
      if (!_searchActive(version)) return;
      for (final p in points.take(2)) {
        if (!_searchActive(version)) return;
        if (!p.latitude.isFinite ||
            !p.longitude.isFinite ||
            p.latitude.abs() > 90 ||
            p.longitude.abs() > 180) {
          continue;
        }
        final point = maps.LatLng(p.latitude, p.longitude);
        try {
          final places = await geo.Geocoding()
              .placemarkFromCoordinates(p.latitude, p.longitude)
              .timeout(const Duration(seconds: 5));
          if (!_searchActive(version)) return;
          final areas = detectedNeighborhoods(places);
          for (final place in places) {
            final city = clean(place.locality ?? '');
            if (widget.forBrowse &&
                safeNeighborhood(city) &&
                cityKey(city) == cityKey(text) &&
                !results.any(
                  (r) => r.city != null && cityKey(r.city!) == cityKey(city),
                )) {
              results.insert(
                0,
                _LocationPrediction(
                  city,
                  'City · India',
                  point: point,
                  city: city,
                ),
              );
            }
          }
          if (areas.isEmpty) continue;
          final area = areas.first;
          results.removeWhere(
            (x) => x.title.toLowerCase() == area.label.toLowerCase(),
          );
          results.add(
            _LocationPrediction(
              area.label,
              'Device address result · verify on map',
              point: point,
            ),
          );
        } catch (_) {
          /* Keep local query suggestions. */
        }
      }
    } catch (_) {
      /* Device geocoding can be unavailable or rate-limited. */
    } finally {
      _lookupRunning = false;
      if (_searchActive(version)) {
        setState(() {
          _suggestions = results.take(5).toList();
          _searchBusy = false;
          _searchError = results.isEmpty
              ? 'No suggestions. Add the city or search the full address.'
              : null;
        });
      }
    }
  }

  Future<void> _chooseSuggestion(_LocationPrediction suggestion) async {
    if (_choosing) return;
    final point = suggestion.point;
    if (point != null && suggestion.city != null && widget.forBrowse) {
      _closeSearch();
      generation++;
      setState(() {
        _citySelection = true;
        pin = point;
        selected = Area(suggestion.city!, suggestion.city!, point: point);
        locating = false;
        resolving = false;
        gpsAccuracy = null;
        note = 'City selected. Confirm to view city posts.';
      });
      await centerOn(point, zoom: 12);
    } else if (point != null) {
      _closeSearch();
      await selectPoint(point, recenter: true);
    } else {
      _search.text = suggestion.title;
      await _searchFullAddress();
    }
  }

  // Existing device geocoder remains available without Places configuration.
  Future<void> _searchFullAddress() async {
    final text = clean(_search.text);
    if (text.length < 3 || _choosing) return;
    final cityMatches = _localSuggestions(text)
        .where((r) => r.city != null && cityKey(r.city!) == cityKey(text))
        .toList();
    if (widget.forBrowse && cityMatches.isNotEmpty) {
      await _chooseSuggestion(cityMatches.first);
      return;
    }
    _debounce?.cancel();
    final version = ++_searchVersion;
    _focus.unfocus();
    setState(() {
      _choosing = true;
      _searchBusy = false;
      _suggestions = [];
      _searchError = null;
    });
    try {
      final points = await geo.Geocoding()
          .locationFromAddress(_addressQuery(text))
          .timeout(const Duration(seconds: 15));
      if (!_searchActive(version)) return;
      if (points.isEmpty) throw StateError('No location');
      final first = points.first;
      if (!first.latitude.isFinite ||
          !first.longitude.isFinite ||
          first.latitude.abs() > 90 ||
          first.longitude.abs() > 180) {
        throw StateError('Invalid map point');
      }
      _closeSearch();
      await selectPoint(
        maps.LatLng(first.latitude, first.longitude),
        recenter: true,
      );
    } catch (_) {
      if (_searchActive(version)) {
        setState(() {
          _choosing = false;
          _searchError = 'Address not found. Try a more specific area and city, or tap the map.';
        });
      }
    }
  }

  Widget _searchPanel(double maxHeight) {
    final showResults =
        _searchOpen && (_search.text.trim().length >= 3 || _choosing);
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: brand.withValues(alpha: .20),
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(2),
            child: TextField(
              controller: _search,
              focusNode: _focus,
              enabled: !_choosing,
              textInputAction: TextInputAction.search,
              onTap: () {
                if (!_searchOpen) setState(() => _searchOpen = true);
              },
              onChanged: _onSearchChanged,
              onSubmitted: (_) => unawaited(_searchFullAddress()),
              style: widget.forPost
                  ? _postChoiceStyle.copyWith(color: const Color(0xFF101E35))
                  : const TextStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF101E35),
                    ),
              cursorColor: brand,
              decoration: InputDecoration(
                hintText: 'Search city, area or address',
                hintStyle: widget.forPost
                    ? _postChoiceStyle.copyWith(color: const Color(0xFF46576A))
                    : const TextStyle(
                        fontSize: 15,
                        height: 1.3,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF46576A),
                      ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: brand,
                  size: 24,
                ),
                suffixIcon: _searchOpen
                    ? IconButton(
                        tooltip: 'Close search',
                        onPressed: _closeSearch,
                        icon: const Icon(Icons.close_rounded, color: brand),
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 17,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: Color(0xFFE2E8EE)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: brand, width: 1.5),
                ),
              ),
            ),
          ),
          if (_searchOpen && !showResults)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 3, 16, 12),
              child: Text(
                'Type at least 3 characters to see suggestions.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: Color(0xFF46576A),
                ),
              ),
            ),
          if (showResults)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchBusy || _choosing)
                      const LinearProgressIndicator(minHeight: 2),
                    if (_choosing)
                      const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('Opening location…'),
                      ),
                    if (!_choosing)
                      for (var i = 0; i < _suggestions.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, indent: 56, endIndent: 14),
                        ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 3,
                          ),
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1CE),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.location_on_outlined,
                              color: brand,
                              size: 22,
                            ),
                          ),
                          title: Text(
                            _suggestions[i].title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: widget.forPost
                                ? _postChoiceStyle
                                : const TextStyle(
                                    fontSize: 15,
                                    height: 1.3,
                                    color: brand,
                                    fontWeight: FontWeight.w600,
                                  ),
                          ),
                          subtitle: _suggestions[i].subtitle.isEmpty
                              ? null
                              : Text(
                                  _suggestions[i].subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                    color: Color(0xFF46576A),
                                  ),
                                ),
                          trailing: const Icon(
                            Icons.north_west,
                            size: 17,
                            color: Color(0xFF67788B),
                          ),
                          onTap: () =>
                              unawaited(_chooseSuggestion(_suggestions[i])),
                        ),
                      ],
                    if (_searchError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          _searchError!,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: Color(0xFF46576A),
                          ),
                        ),
                      ),
                    if (!_choosing)
                      TextButton.icon(
                        onPressed: _searchFullAddress,
                        icon: const Icon(Icons.search),
                        label: const Text('Search full address'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_modeChosen) {
      return Scaffold(
        appBar: AppBar(title: const Text('Update Location')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Choose your location',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  color: brand,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Use GPS or search for a city or area. Confirm your location on the map.',
              ),
              const SizedBox(height: 24),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.my_location, color: brand),
                  title: const Text(
                    'Current Location',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Find my location on the map'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    setState(() => _modeChosen = true);
                    unawaited(currentLocation());
                  },
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.search, color: brand),
                  title: const Text(
                    'Explore Another Location',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Search any city or area to view posts from there.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    setState(() {
                      _modeChosen = true;
                      _searchOpen = true;
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _focus.requestFocus();
                    });
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }
    final busy = locating || resolving;
    final area = selected;
    final keyboardOpen = _localbyKeyboardOpen(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.forBrowse
              ? 'Search Area'
              : widget.forPost
              ? 'Confirm posting location'
              : 'Update Location',
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Stack(
                  children: [
                    Positioned.fill(
                      child: maps.GoogleMap(
                        initialCameraPosition: const maps.CameraPosition(
                          target: maps.LatLng(22.5, 79.5),
                          zoom: 4.5,
                        ),
                        onMapCreated: (value) {
                          controller = value;
                          final point = pin;
                          if (point != null) {
                            unawaited(
                              centerOn(point, zoom: _citySelection ? 12 : 17),
                            );
                          } else if (widget.previous?.point != null) {
                            unawaited(
                              centerOn(widget.previous!.point!, zoom: 14),
                            );
                          }
                        },
                        onTap: (point) {
                          if (_searchOpen) _closeSearch();
                          unawaited(selectPoint(point));
                        },
                        markers: {
                          if (pin != null)
                            maps.Marker(
                              markerId: const maps.MarkerId('chosen'),
                              position: pin!,
                              icon: maps.BitmapDescriptor.defaultMarkerWithHue(
                                maps.BitmapDescriptor.hueViolet,
                              ),
                              draggable: true,
                              onDragEnd: (point) {
                                if (_searchOpen) _closeSearch();
                                unawaited(selectPoint(point));
                              },
                            ),
                        },
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        mapToolbarEnabled: false,
                        zoomControlsEnabled: false,
                        padding: const EdgeInsets.only(bottom: 8),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 24,
                      child: Material(
                        color: Colors.white,
                        elevation: 4,
                        borderRadius: BorderRadius.circular(14),
                        child: IconButton(
                          tooltip: 'Use current location',
                          onPressed: locating
                              ? null
                              : () {
                                  if (_searchOpen) _closeSearch();
                                  unawaited(currentLocation());
                                },
                          icon: const Icon(Icons.my_location, color: brand),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: _searchPanel(
                        (constraints.maxHeight - 84)
                            .clamp(60.0, 310.0)
                            .toDouble(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!keyboardOpen)
              Material(
                color: Colors.white,
                elevation: 5,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC6D4E0),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      if (busy) const LinearProgressIndicator(),

                      const Text(
                        'Selected location',
                        style: TextStyle(fontFamily: PostTypeStyle.family,
                          fontSize: 14,
                          height: 1.3,
                          color: Color(0xFF46576A),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: area == null
                              ? const Color(0xFFF4F7FA)
                              : const Color(0xFFEDF8F0),
                          border: Border.all(
                            color: area == null
                                ? const Color(0xFFE1E7EE)
                                : const Color(0xFF218447),
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              color: brand,
                              size: 26,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (_citySelection ? area?.city : area?.label) ??
                                    (locating
                                        ? 'Finding your location…'
                                        : resolving
                                        ? 'Finding area…'
                                        : 'Choose a point on the map'),
                                style: widget.forPost
                                    ? _postChoiceStyle
                                    : const TextStyle(fontFamily: PostTypeStyle.family,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                              ),
                            ),
                            if (area != null)
                              const Icon(
                                Icons.check_circle,
                                color: Color(0xFF218447),
                                size: 22,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (gpsAccuracy != null)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.my_location,
                              size: 17,
                              color: gpsAccuracy! > 100 ? amberInk : brand,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'GPS accuracy: approximately ${gpsAccuracy!.round()} m',
                                style: const TextStyle(fontFamily: PostTypeStyle.family,
                                  fontSize: 14,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                  color: brand,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (note != null)
                        Padding(
                          padding: EdgeInsets.only(
                            top: gpsAccuracy != null ? 4 : 0,
                          ),
                          child: Text(
                            note!,
                            style: const TextStyle(fontFamily: PostTypeStyle.family,
                              fontSize: 14,
                              height: 1.4,
                              color: Color(0xFF46576A),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _homeActionGold,
                          foregroundColor: _goldInk,
                          minimumSize: const Size(0, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed:
                            area == null ||
                                pin == null ||
                                busy ||
                                _choosing ||
                                (_searchOpen && _search.text.trim().isNotEmpty)
                            ? null
                            : () {
                                if (_searchOpen) _closeSearch();
                                final cityOnly =
                                    widget.forBrowse && _citySelection;
                                Navigator.pop(
                                  context,
                                  Area(
                                    area.city,
                                    cityOnly ? '' : area.name,
                                    point: pin,
                                  ),
                                );
                              },
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(
                          'Confirm Location',
                          style: widget.forPost
                              ? _postChoiceStyle.copyWith(color: _goldInk)
                              : const TextStyle(fontFamily: PostTypeStyle.family, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LocationPrediction {
  const _LocationPrediction(this.title, this.subtitle, {this.point, this.city});
  final String? city;
  final String title, subtitle;
  final maps.LatLng? point;
}
