part of 'main.dart';

// The original posting neighbourhood is public; precise posting coordinates are not stored.
// Near Me uses the selected pin and public neighbourhood estimates.
// Explicit legacy alias from the reported two-phone test; not a global block-name alias.
const _sector18LegacyAreas = [Area('Gurugram', 'Sector 18'), Area('Sarhol', 'B Block')];
bool sameLegacyNeighborhood(Area a, Area b) => a.key == b.key ||
    (_sector18LegacyAreas.any((x) => x.key == a.key) &&
     _sector18LegacyAreas.any((x) => x.key == b.key));
String feedCityGroup(String city) => cityKey(city) == 'sarhol' ? 'gurugram' : cityKey(city);
bool withinFeedRadius(Area target, maps.LatLng center, Area candidate, maps.LatLng point, num radiusKm) {
  if (sameLegacyNeighborhood(target, candidate)) return true;
  if (feedCityGroup(target.city) != feedCityGroup(candidate.city)) return false;
  final distance = Geolocator.distanceBetween(center.latitude, center.longitude, point.latitude, point.longitude);
  return distance.isFinite && distance <= radiusKm * 1000;
}
int _zoneGeneration=0;
class NearbyAreaFeed extends StatefulWidget {
  final String? alertUid;
  const NearbyAreaFeed({super.key,this.alertUid,required this.target,required this.radius,this.citywide=false,required this.center,required this.category,required this.header,required this.card,this.onConfirmLocation,this.onExpandArea,this.lessonFilter='All Posts',this.keyword = '',this.blockedMembers = const <String>{}});
  final Area target;
  final num radius;
  final bool citywide;
  final maps.LatLng? center;
  final String category;
  final Widget header;
  final String keyword,lessonFilter;
  final Set<String> blockedMembers;
  final VoidCallback? onConfirmLocation, onExpandArea;
  final Widget Function(DocumentReference<Map<String,dynamic>>,Map<String,dynamic>) card;
  @override State<NearbyAreaFeed> createState()=>_NearbyAreaFeedState();
}
// Each Firestore whereIn group needs its own live window and paging cursor.
class _FeedTilePage {
  _FeedTilePage(this.query);
  final Query<Map<String, dynamic>> query;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subscription;
  QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
  final live = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
  final older = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
  bool loading = true, more = false, paged = false;
  Object? error;
}

class _NearbyAreaFeedState extends State<NearbyAreaFeed> {
  final subs=<StreamSubscription<QuerySnapshot<Map<String,dynamic>>>>[];
  final results=<String,List<QueryDocumentSnapshot<Map<String,dynamic>>>>{};
  final errors=<String,String>{};
  bool loading=true, catalogueLimited=false, needsLocation=false;
  String? problem;
  int generation=0, unresolved=0, expected=0;
  @override void initState(){super.initState();_reconnected.addListener(_retryNearby);unawaited(load());}
  void _retryNearby() { if (mounted) unawaited(load()); }
  @override void dispose(){_cancelTiles();_reconnected.removeListener(_retryNearby);generation++;for(final sub in subs){unawaited(sub.cancel());}super.dispose();}
  Future<maps.LatLng?> centroid(Area area) => _alertCentroid(area);
  final _lock=PullLock();
  int window=15, listening=0;
  List<Area> current=[];
  int get size=>widget.keyword.trim().isNotEmpty||widget.lessonFilter!='All Posts'?50:window;
  @override void didUpdateWidget(covariant NearbyAreaFeed old){
    super.didUpdateWidget(old);
    if(current.isNotEmpty && size>listening)unawaited(_listen(generation));
  }
  Future<void> load()=>_lock.run(_load);
  Future<void> _load() async {
    _usingRecentPosts = false;
    _usingAreaBackup = false;
    _loggedIndexError = false;
    current=[];window=15;
    _cancelTiles();
    origin=null;
    paging=false;
    final id=++generation;
    final previous = List.of(subs);
    subs.clear();
    if(!mounted||id!=generation)return;
    setState((){loading=true;problem=null;needsLocation=false;results.clear();errors.clear();unresolved=0;expected=0;catalogueLimited=false;});
    for(final sub in previous){await sub.cancel();}
    if(!mounted||id!=generation)return;
    try{
      final selected=<Area>[];
      final target=widget.target, alertUid=widget.alertUid, radius=widget.radius;
      final ticket=alertUid==null?null:_zoneGeneration;
      bool obsolete()=>!mounted||id!=generation||(ticket!=null&&ticket!=_zoneGeneration);
      final areas=<String,Area>{if(target.name.isNotEmpty) target.key:target};
      for(final alias in _sector18LegacyAreas) {
        if(sameLegacyNeighborhood(target,alias))areas.putIfAbsent(alias.key,()=>alias);
      }
      if (!widget.citywide && radius == 0) {
        current = areas.values.toList();
        setState(() { expected = current.length; loading = false; });
        await _listen(id);
        return;
      }
      final center=widget.center??await centroid(target);
      if(obsolete())return;
      origin=center;
      if(center!=null)listenTiles(id,center,radius);
      if(center==null)needsLocation=true;
      // Citywide requires a verifiable grid point, regardless of city labels.
      if(widget.citywide){
        setState((){loading=false;});
        return;
      }
      // Discover neighborhoods in the current city, not an admin allowlist.
      final city=cityKey(target.city);
      final catalogue=feedCityGroup(city)=='gurugram'
        ? FirebaseFirestore.instance.collection('localby_area_catalog').where('city',whereIn:['gurugram','sarhol'])
        : FirebaseFirestore.instance.collection('localby_area_catalog').where('city',isEqualTo:city);
      DocumentSnapshot<Map<String,dynamic>>? cursor;
      var capped=false;
      try {
      for(var page=0;page<2;page++){
        final q=cursor==null?catalogue:catalogue.startAfterDocument(cursor);
        final snapshot=await q.limit(100).get().timeout(const Duration(seconds:15));
        if(obsolete())return;
        for(final d in snapshot.docs){final v=d.data();if(v['city'] is String && v['area'] is String){final a=Area(v['city'] as String,v['area'] as String);if(a.key==d.id && feedCityGroup(a.city)==feedCityGroup(target.city))areas.putIfAbsent(a.key,()=>a);}}
        capped=snapshot.docs.length==100;
        if(!capped)break;
        cursor=snapshot.docs.last;
      }
      if(obsolete())return;
      } catch(e){if(obsolete())return;problem=errorText(e);}
      if(capped)catalogueLimited=true;
      // Show the selected block immediately while other legacy areas resolve.
      if(!widget.citywide && target.name.isNotEmpty && areas.length>1){
        current=[target];
        expected=1;
        unawaited(_listen(id));
      }
      for(final a in areas.values){
        if(obsolete())return;
        // A confirmed selected pin is a safe neighbourhood estimate for its own area.
        // Never substitute it for another neighbourhood or another city.
        if(sameLegacyNeighborhood(target,a)){selected.add(a);continue;}
        if(center==null){unresolved++;continue;}
        final loc=await centroid(a);
        if(obsolete())return;
        if(loc==null){unresolved++;continue;}
        if(withinFeedRadius(target,center,a,loc,radius))selected.add(a);
      }
      if(obsolete())return;

      if(!mounted||id!=generation)return;
      setState((){expected=selected.length;loading=false;});
      if(current.length==1&&selected.length==1&&current.first.key==selected.first.key)return;
      current=selected;
      await _listen(id);
    }catch(e){if(mounted&&id==generation)setState((){loading=false;problem=errorText(e);});}
  }
  // The tile query is independent of area-name geocoding. Newly posted
  // content can appear even when a neighbouring block cannot be resolved.
  maps.LatLng? origin;
  final tilePages = <_FeedTilePage>[];
  bool paging = false;
  bool get tileMore => tilePages.any((p) => p.more);
  bool get tileLoading => tilePages.any((p) => p.loading);
  Object? get tileError => tilePages.map((p) => p.error).whereType<Object>().firstOrNull;

  void _cancelTiles() {
    for (final page in tilePages) {
      page.subscription?.cancel();
    }
    tilePages.clear();
  }

  bool _usingRecentPosts = false;
  bool _usingAreaBackup = false;
  bool _loggedIndexError = false;

  // Bound additional reads if the collection-group query cannot run.
  // Each post still has to pass matchesPostRadius using its own grid point.
  Future<void> _loadCityBackup(int id) async {
    if (!mounted || id != generation || _usingAreaBackup || origin == null) return;
    setState(() {
      _usingAreaBackup = true;
      loading = true;
    });
    final target = widget.target;
    final areas = <String, Area>{
      if (target.name.isNotEmpty) target.key: target,
    };
    try {
      final catalog = FirebaseFirestore.instance.collection('localby_area_catalog');
      final query = feedCityGroup(target.city) == 'gurugram'
          ? catalog.where('city', whereIn: ['gurugram', 'sarhol'])
          : catalog.where('city', isEqualTo: cityKey(target.city));
      final snapshot = await query.limit(12).get().timeout(const Duration(seconds: 15));
      if (!mounted || id != generation) return;
      for (final doc in snapshot.docs) {
        final city = doc.data()['city'], name = doc.data()['area'];
        if (city is! String || name is! String || name.isEmpty) continue;
        final area = Area(city, name);
        if (area.key == doc.id) areas[area.key] = area;
      }
    } catch (error) {
      debugPrint('Localby Citywide catalog: ${error is FirebaseException ? error.code : error.runtimeType}');
    }
    if (!mounted || id != generation) return;
    setState(() {
      current = areas.values.take(12).toList();
      expected = current.length;
      loading = false;
    });
    if (current.isNotEmpty) {
      try {
        await _listen(id);
      } catch (error) {
        if (!mounted || id != generation) return;
        setState(() {
          expected = 0;
          problem = errorText(error);
        });
      }
    }
  }

  String _cityIssue(Object error, bool hasPosts) {
    final code = error is FirebaseException ? error.code : error.runtimeType.toString();
    final description = hasPosts
        ? 'Some posts within $_citywideRadiusKm km may be missing.'
        : 'Could not load all areas within $_citywideRadiusKm km.';
    return '$description ($code)';
  }

  void listenTiles(int id, maps.LatLng pin, num km) {
    final tiles = nearbyTiles(pin, km);
    const batchSize = 20;
    for (var i = 0; i < tiles.length; i += batchSize) {
      final group = tiles.sublist(i, math.min(i + batchSize, tiles.length));
      final page = _FeedTilePage(FirebaseFirestore.instance.collectionGroup('questions')
          .where('status', isEqualTo: 'approved')
          .where('feedTile', whereIn: group)
          .orderBy('createdAt', descending: true).limit(50));
      _watchPage(id, page);
    }
  }

  // If the geographic index is unavailable, use the existing approved-post
  // index. Keep the same grid-distance check before displaying any post.
  void _startRecentPosts(int id) {
    if (!mounted || generation != id || _usingRecentPosts || origin == null) return;
    final query = FirebaseFirestore.instance.collectionGroup('questions')
        .where('status', isEqualTo: 'approved')
        .orderBy('createdAt', descending: true)
        .limit(50);
    _usingRecentPosts = true;
    _cancelTiles();
    _watchPage(id, _FeedTilePage(query));
  }

  void _watchPage(int id, _FeedTilePage page) {
    tilePages.add(page);
    page.subscription = page.query.snapshots(includeMetadataChanges: true).listen((snap) {
      if (!mounted || id != generation || !tilePages.contains(page)) return;
      setState(() {
        page.live.clear();
        for (final doc in snap.docs) {
          page.live[doc.reference.path] = doc;
        }
        if (!page.paged) {
          page.cursor = snap.docs.lastOrNull;
          page.more = snap.docs.length == 50;
        }
        page.loading = false;
        page.error = null;
      });
    }, onError: (Object error) {
      if (!mounted || id != generation || !tilePages.contains(page)) return;
      setState(() {
        page.error = error;
        page.loading = false;
        page.more = false;
      });
      if (widget.citywide && error is FirebaseException) {
        if (!_loggedIndexError) {
          _loggedIndexError = true;
          debugPrint('Localby Citywide: ${error.code}');
          if (error.code == 'failed-precondition') {
            final link = RegExp(r'https://console\.firebase\.google\.com/[^\s]+')
                .firstMatch(error.message ?? '')?.group(0);
            if (link != null) debugPrint('Localby Firestore index: $link');
            assert(() {
              debugPrint(error.message);
              return true;
            }());
          }
        }
        if (error.code == 'failed-precondition' || error.code == 'invalid-argument') {
          if (!_usingRecentPosts) {
            _startRecentPosts(id);
          } else {
            unawaited(_loadCityBackup(id));
          }
        }
      }
    });
  }

  Future<void> nextTilePage() async {
    if (paging || !tileMore) return;
    final id = generation;
    setState(() => paging = true);
    try {
      await Future.wait(tilePages.where((page) => page.more).map((page) async {
        final cursor = page.cursor;
        if (cursor == null) return;
        final snap = await page.query.startAfterDocument(cursor).get();
        if (!mounted || id != generation || !tilePages.contains(page)) return;
        page.paged = true;
        for (final doc in snap.docs) {
          page.older[doc.reference.path] = doc;
        }
        page.cursor = snap.docs.lastOrNull;
        page.more = snap.docs.length == 50;
      }));
    } catch (e) {
      if (mounted && id == generation) message(context, errorText(e));
    } finally {
      if (mounted && id == generation) setState(() => paging = false);
    }
  }
  int revision=0;
  Future<void> _listen(int id) async {
    final rev=++revision;
    final old=List.of(subs);subs.clear();
    listening=size;
    for(final sub in old){unawaited(sub.cancel());}
    final waits=<Future<void>>[];
    for(final a in current){
      var q=questionsFor(a).where('status',isEqualTo:'approved');
      if(widget.category==letsGo){q=q.where('category',whereIn:activityCategories);}
      else if(widget.category!='All'){q=q.where('category',isEqualTo:widget.category);}
      final ready=Completer<void>();
      waits.add(ready.future);
      subs.add(q.orderBy('createdAt',descending:true).limit(listening).snapshots(includeMetadataChanges:true).listen((event){
        if(!event.metadata.isFromCache&&!ready.isCompleted)ready.complete();
        if(mounted&&id==generation&&rev==revision)setState((){results[a.key]=event.docs;errors.remove(a.key);});
      },onError:(Object e){
        if(!ready.isCompleted)ready.complete();
        if(mounted&&id==generation&&rev==revision)setState(()=>errors[a.key]=errorText(e));
      }));
    }
    await Future.wait(waits).timeout(const Duration(seconds:15),onTimeout:(){
      if(mounted&&id==generation&&rev==revision)message(context,'Could not confirm fresh posts. Pull again to retry.');
      return [];
    });
  }
  Widget _emptyFeed(bool searching) => _emptyAreaView(
    searching:searching, city:widget.target.city, citywide:widget.citywide,
    near:widget.radius>=1.5, expand:widget.onExpandArea);
  static Widget _emptyAreaView({required bool searching, required String city,
      required bool citywide, required bool near, required VoidCallback? expand}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 30),
      child: Column(children: [
        Container(width: 58, height: 58, decoration: const BoxDecoration(
          color: Color(0xFFFFF0CB), shape: BoxShape.circle),
          child: Icon(citywide ? Icons.apartment_outlined : Icons.location_on_outlined,
            color: brand, size: 28)),
        const SizedBox(height: 14),
        Text(searching ? 'No matching posts yet' : citywide ? 'No posts within $_citywideRadiusKm km yet' : near ? 'No posts nearby yet' : 'No posts in this area yet',
          textAlign: TextAlign.center, style: const TextStyle(color: brand, fontSize: 18, fontWeight: FontWeight.w800)),
        if (!citywide && expand != null) ...[
          const SizedBox(height: 8),
          Text(near ? 'Try Citywide to see posts within $_citywideRadiusKm km.' : 'Try Near Me to discover posts within 1.5 km.',
            textAlign: TextAlign.center, style: const TextStyle(color: _homeSecondary, fontSize: 13)),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: expand,
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: brand,
              minimumSize:const Size(0,48),padding:const EdgeInsets.symmetric(horizontal:20),
              textStyle:const TextStyle(fontFamily:PostTypeStyle.family,fontSize:14,fontWeight:FontWeight.w700),
              shape: const StadiumBorder()),
            icon: Icon(near ? Icons.apartment_outlined : Icons.my_location, size: 17),
            label: Text(near ? 'Explore Citywide Posts' : 'Explore Near Me')),
        ],
      ]),
    );
  }
  @override Widget build(BuildContext context){
    final candidates=<String,QueryDocumentSnapshot<Map<String,dynamic>>>{
      for(final page in tilePages) ...page.older,
      for(final page in tilePages) ...page.live,
      for(final page in results.values)for(final d in page)d.reference.path:d};
    final docs=candidates.values.where((d){
      final data=d.data();
      if(widget.citywide && !_samePostCity(d.reference.parent.parent?.id,widget.target.city))return false;
      if(!matchesFeedCategory(widget.category,data['category']))return false;
      return matchesPostRadius(data,origin,widget.radius,
        legacyMatch:!widget.citywide && results.containsKey(d.reference.parent.parent?.id));
    }).toList()..sort((a,b){final x=a.data()['createdAt'],y=b.data()['createdAt'];return (y is Timestamp?y.millisecondsSinceEpoch:0).compareTo(x is Timestamp?x.millisecondsSinceEpoch:0);});
    final searching = widget.keyword.trim().isNotEmpty;
    final matching = docs.where((d) =>
      !widget.blockedMembers.contains(d.data()['uid']) && (widget.lessonFilter=='All Posts'||lessonRole(d.data())==widget.lessonFilter) && matchesPostKeyword(d.data(), widget.keyword)).toList();
    // The per-area listeners still work when the tile index is missing.
    final areaFallback = tileError is FirebaseException &&
        (tileError as FirebaseException).code == 'failed-precondition' &&
        results.containsKey(widget.target.key);
    final waiting=loading||tileLoading||results.length+errors.length<expected;
    final more=!waiting&&listening<50&&results.values.any((v)=>v.length==listening);
    void grow(){if(listening>=50)return;window=math.min(50,listening+15);unawaited(_listen(generation));}
    return RefreshIndicator(onRefresh:load,child:NotificationListener<ScrollNotification>(
      onNotification:(n){if(more&&_nextWindow(n)&&results.values.any((v)=>v.length==listening))grow();return false;},
      child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.only(bottom:88),children:[widget.header,
      if(waiting)const LinearProgressIndicator(minHeight:2),
      if(needsLocation)ListTile(title:const Text('Confirm your location'),subtitle:const Text('Select your neighbourhood on the map.'),trailing:TextButton(onPressed:widget.onConfirmLocation,child:const Text('Update Location'))),
      if(problem!=null||errors.isNotEmpty)ListTile(title:Text(problem??'Some areas could not be loaded.'),trailing:TextButton(onPressed:load,child:const Text('Retry'))),
      if (widget.citywide && tileError != null && !loading)
        ListTile(title: Text(_cityIssue(tileError!, matching.isNotEmpty)),
            trailing: TextButton(onPressed: load, child: const Text('Retry'))),
      if (!waiting && !tileMore && !needsLocation && matching.isEmpty &&
          (!widget.citywide || tileError == null) &&
          problem == null && errors.isEmpty)
        if (tileError == null || areaFallback)
          _emptyFeed(searching)
        else
          ListTile(title:Text(errorText(tileError!)),trailing:TextButton(onPressed:load,child:const Text('Retry'))),
      for(final d in matching.take(100))Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:widget.card(d.reference,d.data())),
      if (_usingRecentPosts && tileMore && !waiting && matching.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('No matches in this batch. Check older posts within ${widget.radius} km.'),
        ),
      if(tileMore&&matching.length<100)TextButton(onPressed:paging?null:nextTilePage,child:Text(paging?'Loading…':'Load more nearby posts')),
      if(more)TextButton(onPressed:grow,child:const Text('Load more')),
      if(matching.length>=100)const Padding(padding:EdgeInsets.all(16),child:Text('Showing up to 100 recent posts.')),
      if(searching && results.values.any((page) => page.length >= 50)) const Padding(padding: EdgeInsets.all(16), child: Text('Search covers up to 50 recent posts per loaded area. Older posts may not be included.', style: TextStyle(fontSize: 11, color: Colors.black54))),
    ])));
  }
}
class TutorFeesNote extends StatelessWidget {
  const TutorFeesNote({super.key});
  @override Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 6),
    constraints: const BoxConstraints(minHeight: 30),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
    decoration: BoxDecoration(color: const Color(0xFFFFF0CB), borderRadius: BorderRadius.circular(8)),
    child: const Row(children: [
      Icon(Icons.info_outline, size: 15, color: Color(0xFFA67815)),
      SizedBox(width: 6),
      Expanded(child: Text('Discuss fees directly with each other.',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: brand, height: 1.25))),
    ]),
  );
}
// Pending means incoming messages since your last successfully sent message,
// not whether the conversation has been opened.

// Device-local read watermarks, isolated by account, post and participant.
// Do not touch Firestore notification documents or push delivery.
final _seenRevision = ValueNotifier<int>(0);
SharedPreferences? _seenPrefs;
Future<void>? _seenLoading;
bool _seenReady = false;
final _seenMemory = <String, int>{};
Future<void> _loadSeen() => _seenLoading ??= () async {
  try {
    _seenPrefs = await SharedPreferences.getInstance();
  } catch (_) {
    // In-memory fallback still keeps the current session consistent.
  } finally {
    _seenReady = true;
    _seenRevision.value++;
  }
}();
String _seenKey(String viewer, String peer, String questionPath) =>
    'localby_seen_v1:${Uri.encodeComponent(viewer)}:${Uri.encodeComponent(peer)}:${Uri.encodeComponent(questionPath)}';
int _seenTime(Object? value) => value is Timestamp
    ? value.seconds * 1000000 + value.nanoseconds ~/ 1000 : -1;
int _seenAt(String key) => _seenMemory[key] ?? _seenPrefs?.getInt(key) ?? -1;
Future<void> _saveSeen(String key, int stamp) async {
  if (stamp <= _seenAt(key)) return;
  _seenMemory[key] = stamp;
  _seenRevision.value++;
  try {
    await _seenPrefs?.setInt(key, stamp);
  } catch (_) {
    // Do not interrupt chat if local persistence fails.
  }
}

typedef _ChatDoc = QueryDocumentSnapshot<Map<String,dynamic>>;

class _ThreadSummary {
  _ThreadSummary(this.uid, this.roots, Map<String,List<_ChatDoc>> children, this.viewer) {
    messages = [...roots, for (final root in roots) ...?children[root.reference.path]];
    messages.sort((a,b) => compareConversationMessages(a.data()['createdAt'], a.reference.path, b.data()['createdAt'], b.reference.path));
    final committed = messages.where((d) => !d.metadata.hasPendingWrites).toList();
    final key = _seenKey(viewer, uid, roots.first.reference.parent.parent!.path);
    var boundary = _seenAt(key);
    // Migration: conversations already answered before this update remain read.
    for (final doc in committed) {
      if (doc.data()['uid'] == viewer) {
        boundary = math.max(boundary, _seenTime(doc.data()['createdAt']));
      }
    }
    pending = committed.where((doc) {
      final data = doc.data();
      return !_hiddenMessage(data,viewer) && data['uid'] is String && data['uid'] != viewer && data['seenAt']==null &&
          _seenTime(data['createdAt']) > boundary;
    }).length;
    capped = roots.length == 100 || roots.any((r) => children[r.reference.path]?.length == 50);
  }
  final String uid;
  final String viewer;
  final List<_ChatDoc> roots;
  late final List<_ChatDoc> messages;
  late final int pending;
  late final bool capped;
  _ChatDoc get latest {
    for(final doc in messages){
      if(!_hiddenMessage(doc.data(),viewer))return doc;
    }
    return messages.first;
  }
}

// Reuse the existing participant-only Firestore paths. No new writes or rules.
class _ThreadSummaries extends StatefulWidget {
  const _ThreadSummaries({super.key,required this.roots, required this.viewer, required this.builder});
  final List<_ChatDoc> roots;
  final String viewer;
  final Widget Function(List<_ThreadSummary>, bool) builder;
  @override State<_ThreadSummaries> createState() => _ThreadSummariesState();
}
class _ThreadSummariesState extends State<_ThreadSummaries> {
  final subscriptions = <String,StreamSubscription<QuerySnapshot<Map<String,dynamic>>>>{};
  final children = <String,List<_ChatDoc>>{};
  final failed = <String>{};
  @override void initState() {
    super.initState();
    _seenRevision.addListener(_seenChanged);
    unawaited(_loadSeen());
    sync();
  }
  void _seenChanged() { if (mounted) setState(() {}); }
  @override void didUpdateWidget(covariant _ThreadSummaries oldWidget) { super.didUpdateWidget(oldWidget); sync(); }
  void sync() {
    final paths = widget.roots.map((r) => r.reference.path).toSet();
    for (final path in subscriptions.keys.toList()) {
      if (!paths.contains(path)) { subscriptions.remove(path)?.cancel(); children.remove(path); failed.remove(path); }
    }
    for (final root in widget.roots) {
      final path = root.reference.path;
      // A new local answer is visible before the server can authorize its children.
      if (subscriptions.containsKey(path) || root.metadata.hasPendingWrites) continue;
      subscriptions[path] = root.reference.collection('private_replies').orderBy('createdAt', descending:true).limit(50).snapshots(includeMetadataChanges:true).listen((s) {
        if (mounted && subscriptions.containsKey(path)) setState(() { children[path] = s.docs; failed.remove(path); });
      }, onError: (Object e) {
        if (mounted && subscriptions.containsKey(path)) setState(() { failed.add(path); children.remove(path); });
      });
    }
  }
  @override void dispose() { _seenRevision.removeListener(_seenChanged); for (final sub in subscriptions.values) { sub.cancel(); } subscriptions.clear(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final grouped = <String,List<_ChatDoc>>{};
    for (final root in widget.roots) {
      final uid = root.data()['uid'];
      if (uid is String) grouped.putIfAbsent(uid, () => []).add(root);
    }
    final rows = grouped.entries.map((e) {
      e.value.sort((a,b) => compareConversationMessages(a.data()['createdAt'], a.reference.path, b.data()['createdAt'], b.reference.path));
      return _ThreadSummary(e.key,e.value,children,widget.viewer);
    }).toList();
    rows.sort((a,b) => compareConversationMessages(a.latest.data()['createdAt'], a.latest.reference.path, b.latest.data()['createdAt'], b.latest.reference.path));
    return widget.builder(rows, _seenReady && failed.isEmpty && children.length == widget.roots.length);
  }
}

Widget _pendingBadge(int count, {bool capped = false}) => count <= 0 ? const SizedBox.shrink() : Container(
  margin: const EdgeInsets.only(left:5), padding: const EdgeInsets.symmetric(horizontal:6,vertical:3),
  decoration: BoxDecoration(color:gold,borderRadius:BorderRadius.circular(20)),
  child: Text('$count${capped ? '+' : ''}',style:const TextStyle(fontSize:11,fontWeight:FontWeight.w800,color:brand)));

class DirectReplyCount extends StatefulWidget {
  const DirectReplyCount({super.key,required this.question,required this.user,required this.isOwner, this.blockedMembers = const <String>{}});
  final Set<String> blockedMembers;
  final DocumentReference<Map<String,dynamic>> question;
  final User user;
  final bool isOwner;
  @override State<DirectReplyCount> createState()=>_DirectReplyCountState();
}
class _DirectReplyCountState extends State<DirectReplyCount>{
  late Stream<QuerySnapshot<Map<String,dynamic>>> stream;
  void setup(){Query<Map<String,dynamic>> q=widget.question.collection('answers');if(!widget.isOwner)q=q.where('uid',isEqualTo:widget.user.uid);stream=q.orderBy('createdAt',descending:true).limit(100).snapshots(includeMetadataChanges:true);}
  @override void initState(){super.initState();setup();}
  @override void didUpdateWidget(covariant DirectReplyCount old){super.didUpdateWidget(old);if(old.question.path!=widget.question.path||old.user.uid!=widget.user.uid||old.isOwner!=widget.isOwner)setup();}
  @override Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: stream, builder: (context, s) {
      final docs = s.data?.docs;
      if (s.hasError || docs == null) {
        return widget.isOwner ? _planLabel(0, ownerLabel: s.hasError ? 'Replies' : PostConversationLabel.loading) : const _OtherPostMessageLabel();
      }
      // For another member's post, only subscribe to the viewer's own roots.
      // The existing seen watermark uses the root author on both chat and feed.
      final roots = widget.isOwner
          ? _visibleReplyRoots(docs, widget.user.uid, widget.blockedMembers)
          : docs.where((d) => d.data()['uid'] == widget.user.uid).toList();
      if (!widget.isOwner && roots.isEmpty) return const _OtherPostMessageLabel();
      return _ThreadSummaries(key: ValueKey('${widget.question.path}:${widget.user.uid}'), roots: roots, viewer: widget.user.uid, builder: (rows, ready) {
        // LOCALBY_OTHER_POST_MESSAGE_V8: normal Message label when no unseen messages.
        if (!widget.isOwner) {
          final unread = rows.fold<int>(0, (total, row) => total + row.pending);
          if (!ready || unread == 0) return const _OtherPostMessageLabel();
          final limited = docs.length == 100 || rows.any((r) => r.capped);
          return _unreadLabel(unread,limited);
        }
        final count = rows.fold<int>(0, (total, row) => total + row.pending);
        final capped = docs.length == 100 || rows.any((r) => r.capped);
        return _planLabel(ready?count:0,capped:capped,ownerLabel:'Replies (${rows.map((r) => r.uid).toSet().length}${docs.length == 100 ? '+' : ''})');
      });
    });
  }
}

// Keep the normal chat action visible even before the first conversation.
class _OtherPostMessageLabel extends StatelessWidget {
  const _OtherPostMessageLabel();
  @override Widget build(BuildContext context) => const Text('Message', style: _postMessageStyle);
}

// Both the feed and the owner conversation list use the same visible roots.
List<_ChatDoc> _visibleReplyRoots(Iterable<_ChatDoc> docs, String ownerUid, Set<String> blocked) =>
    docs.where((d) {
      final uid = d.data()['uid'];
      return uid is String && uid != ownerUid && !blocked.contains(uid);
    }).toList();

// Conversation list: selecting a member opens a dedicated live chat route.
class OwnerReplyCards extends StatelessWidget {
  const OwnerReplyCards({super.key, required this.user, required this.roots});
  final User user;
  final List<QueryDocumentSnapshot<Map<String,dynamic>>> roots;
  @override Widget build(BuildContext context) => _ThreadSummaries(
    roots: roots, viewer: user.uid, builder: (rows, ready) => ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 10), child: Text(
          'Conversation (${rows.map((r) => r.uid).toSet().length}${roots.length == 100 ? '+' : ''})',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: brand))),
        if (!ready) const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Some message previews may be unavailable.', style: TextStyle(fontSize: 11, color: Colors.black54))),
        for (final row in rows) _tile(context, row, ready),
      ]));
  Widget _tile(BuildContext context, _ThreadSummary row, bool ready) {
    final latest = row.latest.data();
    final root = row.roots.last;
    final name = '${root.data()['author'] ?? 'Member'}';
    void open() => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => AnswersPage(
      question: root.reference.parent.parent!, user: user, responderUid: row.uid)));
    return Card(key: ValueKey(row.uid), color: Colors.white,
      margin: const EdgeInsets.only(bottom: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13),
        side: const BorderSide(color: Color(0xFFE1E7EE))),
      child: Row(children: [
        Expanded(child: InkWell(onTap: open, borderRadius: BorderRadius.circular(13),
          child: Padding(padding: const EdgeInsets.fromLTRB(11, 12, 4, 12), child: Row(children: [
            MemberProfileLink(viewer:user,uid:row.uid,child:SyncedAvatar(viewer: user, uid: row.uid, fallback: name, radius: 23)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MemberProfileLink(viewer:user,uid:row.uid,child:SyncedAuthor(viewer: user, uid: row.uid, fallback: name, builder: (n) => Text(n,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: brand)))),
              const SizedBox(height: 4),
              Text(_hiddenMessage(latest,user.uid)?'No messages':'${latest['uid'] == user.uid ? 'You: ' : ''}${latest['text'] ?? ''}'.replaceAll(RegExp(r'\s+'), ' '),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.25, color: Color(0xFF172536))),
              const SizedBox(height: 3),
              Text(replyTimeLabel(latest['createdAt']), style: const TextStyle(fontSize: 10, color: Colors.black54)),
            ])),
            if (ready && row.pending > 0) Tooltip(message: 'Message', child: _pendingBadge(row.pending, capped: row.capped)),
            const SizedBox(width: 4), const Icon(Icons.chevron_right, size: 19, color: brand),
          ])))),
        // The conversation menu targets the original incoming reply, never your own latest message.
        ReplyMenu(user: user, ref: root.reference, data: root.data(), questionOwner: true),
      ]));
  }
}
// One shared card contains the active reply header, messages and composer.
// The inactive preview list may shrink when typing; it never duplicates the
// active card or scrolls the composer behind the navigation bar.
class PinnedConversationLayout extends StatelessWidget {
  const PinnedConversationLayout({super.key, required this.previews,
    required this.header, required this.conversation, required this.keyboardOpen});
  final Widget previews, header, conversation;
  final bool keyboardOpen;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final height = constraints.maxHeight;
    final previewHeight = !keyboardOpen && height >= 340 ? math.min(115.0, height * .24) : 0.0;
    final headerLimit = math.max(0.0, math.min(keyboardOpen ? 60.0 : 104.0, height - previewHeight - 112.0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: previewHeight, child: Offstage(offstage: previewHeight == 0, child: previews)),
      Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(12,2,12,4),child: Card(
        key: const ValueKey('active-reply-card'), color: Colors.white, margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),side: const BorderSide(color: Color(0xFFE1E7EE))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,children:[
          if(headerLimit>0) ConstrainedBox(constraints:BoxConstraints(maxHeight:headerLimit),child:SingleChildScrollView(primary:false,child:header)),
          if(headerLimit>0) const Divider(height:1,color:Color(0xFFE1E7EE)),
          Expanded(key: const ValueKey('active-conversation-body'), child: conversation),
        ]),
      ))),
    ]);
  });
}

// The preview and View chat button toggle the same inline conversation.
class ChatPreviewTap extends StatelessWidget {
  const ChatPreviewTap({super.key, required this.onTap, required this.expanded, required this.child});
  final VoidCallback onTap;
  final bool expanded;
  final Widget child;
  @override Widget build(BuildContext context) => Semantics(
    button:true, expanded:expanded,
    child:InkWell(onTap:onTap,borderRadius:BorderRadius.circular(8),
      child:Padding(padding:const EdgeInsets.symmetric(vertical:3),child:child)));
}

// The post never belongs to the conversation's scrolling list. Very long
// posts can scroll within their own bounded panel, including with a keyboard.
class FixedReplyLayout extends StatefulWidget {
  const FixedReplyLayout({super.key, required this.post, required this.conversation,this.preview});
  final Widget post, conversation;
  final String? preview;
  @override State<FixedReplyLayout> createState()=>_FixedReplyLayoutState();
}
class _FixedReplyLayoutState extends State<FixedReplyLayout> {
  bool expanded = true;
  @override void didUpdateWidget(covariant FixedReplyLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if(oldWidget.preview!=widget.preview) expanded=true;
  }
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final height = constraints.maxHeight;
    // Size the pinned post to its actual content, including while typing.
    // Reserve space for the chat controls and composer. Only exceptionally
    // long posts or very short viewports need their own scrolling panel.
    final reservedChatHeight = math.min(305.0, height);
    final headerLimit = math.max(0.0, height - reservedChatHeight - 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (headerLimit > 0) ...[
        AnimatedSize(duration:const Duration(milliseconds:180),alignment:Alignment.topCenter,
          child:ConstrainedBox(constraints:BoxConstraints(maxHeight:headerLimit),
            child:Material(color:Colors.white,child:Column(mainAxisSize:MainAxisSize.min,children:[
              if(widget.preview!=null) SizedBox(height:math.min(44.0,headerLimit),child:InkWell(
                onTap:()=>setState(()=>expanded=!expanded),
                child:Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Row(children:[
                  const Icon(Icons.description_outlined,size:18,color:brand),const SizedBox(width:8),
                  Expanded(child:Text(expanded?'Post':widget.preview!.replaceAll(RegExp(r'\s+'),' '),
                    overflow:TextOverflow.ellipsis,maxLines:1,style:const TextStyle(fontWeight:FontWeight.w600,color:brand))),
                  const SizedBox(width:6),Text(expanded?'Hide post':'View post',style:const TextStyle(fontWeight:FontWeight.w600,color:brand)),
                  Icon(expanded?Icons.keyboard_arrow_up:Icons.keyboard_arrow_down,color:brand),
                ])))),
              if(expanded) Flexible(child:SingleChildScrollView(primary:false,child:widget.post)),
            ])))),

        const Divider(height: 1, thickness: 1, color: Color(0xFFE3E8EF)),
      ],
      Expanded(key: const ValueKey('fixed-conversation'), child: widget.conversation),
    ]);
  });
}

// Existing root and per-answer subcollection, rendered as one conversation.
class ConversationComposer extends StatelessWidget {
  const ConversationComposer({super.key, required this.controller, required this.busy, required this.onSend, this.keepKeyboard = false,this.onEdit});
  final VoidCallback? onEdit;
  final TextEditingController controller;
  final bool busy, keepKeyboard;
  final VoidCallback onSend;
  @override Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE1E7EE)))),
    padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: TextField(controller: controller, onChanged:(_)=>onEdit?.call(),enabled: !busy || keepKeyboard,
        maxLength: 500, minLines: 1, maxLines: 3, textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontFamily:_requestFont,fontSize: 15, height: 1.25, color: brand),
        decoration: InputDecoration(hintText: 'Write a message…', counterText: '', isDense: true,
          filled: true, fillColor: const Color(0xFFF5F7FA),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Color(0xFFDCE4ED))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: brand, width: 1.4)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24))))),
      const SizedBox(width: 7),
      IconButton.filled(style: IconButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, minimumSize: const Size(48, 48)),
        onPressed: busy ? null : onSend,
        icon: busy ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: brand)) : const Icon(Icons.send_rounded, size: 21),
        tooltip: 'Send reply'),
    ]));
}
class DirectConversation extends StatefulWidget {
  const DirectConversation({super.key, required this.user, required this.roots, required this.questionOwner, required this.peer, required this.proof});
  final User user;
  final List<QueryDocumentSnapshot<Map<String,dynamic>>> roots;
  final bool questionOwner;
  final Object? peer;
  final ValueNotifier<String?> proof;
  @override State<DirectConversation> createState() => _DirectConversationState();
}
class _DirectConversationState extends State<DirectConversation> with WidgetsBindingObserver {
  final text = TextEditingController();
  bool busy = false;
  // Legacy roots are grouped only when a conversation is opened. Existing bounded reads and rules remain in force.
  final subscriptions = <String, StreamSubscription<QuerySnapshot<Map<String,dynamic>>>>{};
  final children = <String, List<QueryDocumentSnapshot<Map<String,dynamic>>>>{};
  final failures = <String, Object>{};
  @override void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openDirectChats.add(this);
    unawaited(_loadSeen().then((_) { if (mounted) setState(() {}); }));
    syncRoots();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {receiptEpoch++;});
  }
  bool _showsReplyChat(String uid, String answerPath) => mounted &&
      widget.user.uid == uid && ModalRoute.of(context)?.isCurrent == true &&
      widget.roots.any((root) => root.reference.path == answerPath);
  void _markDisplayedConversation(List<_ChatDoc> docs) {
    if (!_seenReady || widget.roots.isEmpty ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final peer = widget.roots.first.data()['uid'];
    if (peer is! String) return;
    final key = _seenKey(widget.user.uid, peer, widget.roots.first.reference.parent.parent!.path);
    var newest = -1;
    for (final doc in docs) {
      final data = doc.data();
      if (!doc.metadata.hasPendingWrites && data['uid'] is String && data['uid'] != widget.user.uid) {
        newest = math.max(newest, _seenTime(data['createdAt']));
      }
    }
    if (newest <= _seenAt(key)) return;
    final stamp = newest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.user.uid ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          widget.roots.isEmpty) {
        return;
      }
      final currentPeer = widget.roots.first.data()['uid'];
      if (currentPeer is! String || key != _seenKey(widget.user.uid, currentPeer,
          widget.roots.first.reference.parent.parent!.path)) {
        return;
      }
      unawaited(_saveSeen(key, stamp));
    });
  }
  @override void didUpdateWidget(covariant DirectConversation oldWidget) { super.didUpdateWidget(oldWidget); syncRoots(); }
  final retried = <String>{};
  Future<void> retryReplies(String path, Object error) async {
    final code = error is FirebaseException ? error.code : 'unknown';
    debugPrint('Localby private replies: $code');
    if (!retried.add(path)) return;
    try {
      if (code == 'permission-denied' || code == 'unauthenticated') {
        await widget.user.getIdToken(true).timeout(const Duration(seconds: 8));
      }
      await Future<void>.delayed(const Duration(milliseconds: 750));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.user.uid ||
          !identical(failures[path], error)) {
        return;
      }
      subscriptions.remove(path)?.cancel();
      setState(() => failures.remove(path));
      syncRoots();
    } catch (e) {
      debugPrint('Chat reconnect failed: ${e.runtimeType}');
    }
  }

  void syncRoots() {
    final paths = widget.roots.map((d) => d.reference.path).toSet();
    for (final path in subscriptions.keys.toList()) {
      if (!paths.contains(path)) { subscriptions.remove(path)?.cancel(); children.remove(path); failures.remove(path); }
    }
    for (final root in widget.roots) {
      final path = root.reference.path;
      // A new local answer is visible before the server can authorize its children.
      if (subscriptions.containsKey(path) || root.metadata.hasPendingWrites) continue;
      subscriptions[path] = root.reference.collection('private_replies').orderBy('createdAt', descending: true).limit(50).snapshots(includeMetadataChanges: true).listen((snapshot) {
        if (mounted && subscriptions.containsKey(path)) setState(() { children[path] = snapshot.docs; failures.remove(path); });
      }, onError: (Object error) {
        if (!mounted || !subscriptions.containsKey(path)) return;
        setState(() { failures[path] = error; children.remove(path); });
        unawaited(retryReplies(path, error));
      });
    }
  }
  @override void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _openDirectChats.remove(this);
    for (final sub in subscriptions.values) { sub.cancel(); }
    subscriptions.clear();
    text.dispose();
    super.dispose();
  }
  String? warning;
  _ChatDoc get root {
    // Avoid passing an orElse callback to a list of Firestore's concrete snapshots.
    for (final doc in widget.roots) {
      if (doc.data().containsKey('requestState')) return doc;
    }
    return widget.roots.last;
  }
  String get status => _requestState(root.data());
  bool get locked => status=='declined' || (status=='pending' && !widget.questionOwner &&
      (children[root.reference.path]?.isNotEmpty ?? false));
  Future<void> decide(String action) async {
    if(busy || !widget.questionOwner || status!='pending')return;
    setState(()=>busy=true);
    try{
      if(action=='report'){
        final replies=children[root.reference.path];
        await _reportAndBlock(context,widget.user,root.data()['uid'] as String,root.reference,
          replies!=null && replies.isNotEmpty ? replies.first.reference.path : root.reference.path);
      }else{
        await root.reference.update({'requestState':action});
      }
    }catch(e){if(mounted)message(context,errorText(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Widget controls(BuildContext context) {
    final owner=widget.questionOwner;
    final pending=status=='pending';
    final keyboard=MediaQuery.viewInsetsOf(context).bottom>0;
    return Column(mainAxisSize:MainAxisSize.min,children:[
      if(!keyboard && status=='accepted') _PrivacyLine(widget.user,widget.peer),
      if(status=='declined')
        const _ChatNotice('Request closed','You can no longer send messages on this request.',icon:Icons.lock_outline)
      else if(locked)
        const _ChatNotice('Request pending','You’ve sent 2 messages. You can send more once the post owner accepts or replies.')
      else if(pending && owner && warning==null && !keyboard)
        _ChatNotice('Message request','Accept or reply to continue chatting.',icon:Icons.chat_bubble_outline,
          actions:Column(mainAxisSize:MainAxisSize.min,children:[
            Row(children:[
              Expanded(child:FilledButton(style:FilledButton.styleFrom(backgroundColor:brand,padding:const EdgeInsets.symmetric(horizontal:5)),
                onPressed:busy?null:()=>decide('accepted'),child:const Text('Accept'))),
              const SizedBox(width:10),
              Expanded(child:OutlinedButton(style:OutlinedButton.styleFrom(foregroundColor:brand,padding:const EdgeInsets.symmetric(horizontal:5)),
                onPressed:busy?null:()=>decide('declined'),child:const Text('Decline'))),
            ]),
            TextButton.icon(onPressed:busy?null:()=>decide('report'),
              style:TextButton.styleFrom(foregroundColor:const Color(0xffa02020)),
              icon:const Icon(Icons.shield_outlined,size:17),label:const Text('Report & block')),
          ]))
      else if(pending && warning==null)
        Padding(padding:const EdgeInsets.all(6),child:Text(owner?'Replying accepts this request.':'1 message left until your request is accepted.',style:_smallHint)),
      if(warning!=null && !locked) _warningCard(warning!,()=>setState(()=>warning=null)),
      if(!locked)
        ConversationComposer(controller:text,busy:busy,onSend:send,keepKeyboard:true,
          onEdit:(){if(warning!=null)setState(()=>warning=null);})
      else
        Padding(padding:const EdgeInsets.fromLTRB(12,0,12,8),child:TextField(
          enabled:false,decoration:InputDecoration(prefixIcon:const Icon(Icons.lock_outline,size:18),
          hintText:pending?'Waiting for acceptance':'Chat closed',border:OutlineInputBorder(borderRadius:BorderRadius.circular(28))))),
    ]);
  }
  Future<void> send()async{
    final value=text.text.trim();if(busy||value.isEmpty||value.length>500)return;
    if(locked)return;
    if(root.metadata.hasPendingWrites){
      message(context,'Waiting for the first message to sync.');
      return;
    }
    setState(()=>busy=true);
    try{
      await _checkLocalbyText(value);
      if (!mounted) return;
      final answerRef = root.reference;
      final question=answerRef.parent.parent!;
      final q=(await question.get()).data();final a=(await answerRef.get()).data();
      if(q==null||a==null||q['status']!='approved')throw Exception('Thread no longer available.');
      final owner=q['uid'], responder=a['uid'];
      if(owner is! String||responder is! String||owner==responder||!{owner,responder}.contains(widget.user.uid))throw Exception('Thread unavailable.');
      final recipient=owner==widget.user.uid?responder:owner;
      final gate=_requestState(a);
      if(gate=='declined')return;
      final ref=answerRef.collection('private_replies').doc(
        gate=='pending' && !widget.questionOwner?'second_${answerRef.id}':null);
      final author=await currentAuthor(widget.user);
      final batch=communityDb.batch();
      if(gate=='pending' && widget.questionOwner)batch.update(answerRef,{'requestState':'accepted'});
      batch.set(ref,{'uid':widget.user.uid,'author':author,'text':value,'createdAt':FieldValue.serverTimestamp()});
      batch.set(noticesFor(recipient).doc(ref.id),{'senderUid':widget.user.uid,'questionPath':question.path,'areaId':question.parent.parent!.id,'questionId':question.id,'answerId':answerRef.id,'replyId':ref.id,'createdAt':FieldValue.serverTimestamp(),'read':false});
      await batch.commit();
      if(mounted&&text.text.trim()==value){text.clear();setState(()=>warning=null);}
    }on _SafetyError catch(e){
      if(mounted && text.text.trim()==value)setState(()=>warning=_warningText(e));
    }catch(e){if(mounted)message(context,errorText(e));}finally{if(mounted)setState(()=>busy=false);}
  }
  int receiptEpoch=0;
  final _marking=<String>{};
  Future<void> _acknowledge(_ChatDoc doc) async {
    if(!mounted || status!="accepted")return;
    final path=doc.reference.path;
    if(!mounted || ModalRoute.of(context)?.isCurrent!=true ||
        WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed ||
        FirebaseAuth.instance.currentUser?.uid!=widget.user.uid ||
        doc.data()['uid']==widget.user.uid || doc.data()['seenAt']!=null ||
        doc.metadata.hasPendingWrites || !_marking.add(path)) {
      return;
    }
    try {
      await doc.reference.update({'seenAt':FieldValue.serverTimestamp()});
      await _dismissPushNotice(widget.user.uid,doc.id);
    } catch(e){_pushLog('direct read receipt',e);}
    finally{_marking.remove(path);}
  }
  Widget bubble(List<_ChatDoc> docs,int i,int lastRead){
    final doc=docs[i];
    final body=_messageBubble(widget.user,widget.questionOwner,docs,i,lastRead,restricted:status!="accepted");
    if(status!="accepted")return body;
    if(doc.data()['uid']==widget.user.uid || doc.data()['seenAt']!=null ||
        doc.metadata.hasPendingWrites) {
      return body;
    }
    return VisibilityDetector(key:ValueKey((identityHashCode(this),receiptEpoch,doc.reference.path)),
      onVisibilityChanged:(v){
        if(v.visibleFraction>=.5 || v.visibleBounds.height>=140)unawaited(_acknowledge(doc));
      },child:body);
  }
  @override Widget build(BuildContext context) {
    final loading = children.length + failures.length < widget.roots.length;
    final problem = failures.isEmpty ? null : failures.values.first;
    final docs = <QueryDocumentSnapshot<Map<String,dynamic>>>[...widget.roots, for (final replies in children.values) ...replies];
    docs.sort((a,b) => compareConversationMessages(a.data()['createdAt'], a.reference.path, b.data()['createdAt'], b.reference.path));
    // Keep original snapshots in roots/children for membership and the request cap.
    docs.removeWhere((doc)=>_hiddenMessage(doc.data(),widget.user.uid));
    if (!loading && problem == null) _markDisplayedConversation(docs);
    final lastRead=_lastReadIndex(docs,widget.user.uid);
    final responder=widget.roots.first.data()['uid'];
    String? answerId;
    for(final root in widget.roots){
      if(children[root.reference.path]?.any((r)=>r.data()['uid']!=responder&&!r.metadata.hasPendingWrites)==true){
        answerId=root.id;
        break;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)widget.proof.value=answerId;});
    return _threadLayout(
      ColoredBox(color: const Color(0xFFF0F4F8), child: Align(alignment: Alignment.topCenter,
        child: docs.isEmpty ? const Center(child:Text('No messages')) :
          ListView.builder(primary: false, reverse: true, shrinkWrap: docs.length <= 12, padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
          itemCount: docs.length, itemBuilder: (context, i) => KeyedSubtree(key: ValueKey(docs[i].reference.path), child: bubble(docs,i,lastRead))))),
      _footerFrame([
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (problem != null)
          TextButton.icon(
            icon:const Icon(Icons.refresh),
            label:Text('Replies unavailable (${problem is FirebaseException ? problem.code : "connection"}). Retry'),
            onPressed:(){
              for(final path in failures.keys.toList()){
                subscriptions.remove(path)?.cancel();
              }
              setState(failures.clear);
              syncRoots();
            }),
        controls(context),
      ]),
    );
  }
}

// Newest first for a reversed list. Pending local server timestamps stay at the bottom.
int compareConversationMessages(Object? a, String aPath, Object? b, String bPath) {
  if (a is Timestamp && b is Timestamp) {
    final order = b.compareTo(a);
    if (order != 0) return order;
  } else if (a is Timestamp) { return 1; }
  else if (b is Timestamp) { return -1; }
  return aPath.compareTo(bPath);
}

final _alertCenters=<String,maps.LatLng>{};
Future<maps.LatLng?> _alertCentroid(Area area) async {
    if(_alertCenters.containsKey(area.key))return _alertCenters[area.key];
    try {
      final points = await geo.Geocoding().locationFromAddress('${area.label}, India').timeout(const Duration(seconds: 8));
      if (points.isEmpty) return null;
      final point = points.first;
      // Fail closed on ambiguous results: a resolved point must belong to the requested city.
      final places = await geo.Geocoding().placemarkFromCoordinates(point.latitude, point.longitude).timeout(const Duration(seconds: 8));
      final matchingCity = places.any((p) {
        final locality = clean(p.locality ?? '');
        return feedCityGroup(locality.isEmpty ? (p.subAdministrativeArea ?? '') : locality) == feedCityGroup(area.city);
      });
      if (!matchingCity) return null;
      // Require the named neighbourhood, rather than accepting a city-centre fallback.
      if (area.name.isNotEmpty && !detectedNeighborhoods(places).any((a) => sameLegacyNeighborhood(a, area))) return null;
      return _alertCenters[area.key] = maps.LatLng(point.latitude, point.longitude);
    } catch (_) { return null; }
  }

Future<void> _refreshAlertAreas(String uid, Area target, int ticket) async {
  bool current()=>ticket==_zoneGeneration && FirebaseAuth.instance.currentUser?.uid==uid;
  try {
    final center=target.point??await _alertCentroid(target);
    if(!current())return;
    final inner=<String>{target.key}, outer=<String>{target.key};
    for(final a in _sector18LegacyAreas){if(sameLegacyNeighborhood(target,a)){inner.add(a.key);outer.add(a.key);}}
    final city=cityKey(target.city);
    final catalogue=feedCityGroup(city)=='gurugram'
      ? communityDb.collection('localby_area_catalog').where('city',whereIn:['gurugram','sarhol'])
      : communityDb.collection('localby_area_catalog').where('city',isEqualTo:city);
    DocumentSnapshot<Map<String,dynamic>>? cursor;
    for(var page=0;page<2;page++){
      final q=cursor==null?catalogue:catalogue.startAfterDocument(cursor);
      final snap=await q.limit(100).get(const GetOptions(source:Source.server)).timeout(const Duration(seconds:15));
      if(!current())return;
      for(final doc in snap.docs){
        final d=doc.data();if(d['city'] is! String||d['area'] is! String)continue;
        final a=Area(d['city'] as String,d['area'] as String);
        if(a.key!=doc.id||feedCityGroup(a.city)!=feedCityGroup(target.city))continue;
        if(sameLegacyNeighborhood(target,a)){inner.add(a.key);outer.add(a.key);continue;}
        if(center==null)continue;
        final point=await _alertCentroid(a);if(!current())return;
        if(point==null)continue;
        if(withinFeedRadius(target,center,a,point,0.5))inner.add(a.key);
        if(withinFeedRadius(target,center,a,point,1.5))outer.add(a.key);
      }
      if(snap.docs.length<100)break;
      cursor=snap.docs.last;
    }
    if(current())await _syncZones(uid,target.key,inner.toList(),outer.toList());
  }catch(e){_pushLog('nearby refresh',e);}
}


bool _samePostCity(String? areaId,String city){
  if(areaId==null||city.trim().isEmpty)return false;
  final end=areaId.indexOf('|');
  if(end<1)return false;
  try{
    return feedCityGroup(Uri.decodeComponent(areaId.substring(0,end)))==feedCityGroup(city);
  }on ArgumentError{return false;}on FormatException{return false;}
}
