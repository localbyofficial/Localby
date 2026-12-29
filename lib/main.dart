import 'localby_post_card.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/rendering.dart' show RenderBox, RenderRepaintBoundary;
import 'dart:ui' as ui;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as localnot;
import 'dart:math' as math;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform, debugPrint, ValueNotifier;
import 'package:google_maps_flutter/google_maps_flutter.dart' as maps;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
part 'moderation.dart';
part 'request_ui.dart';
part 'studio.dart';
part 'app_update.dart';
part 'browse_posts.dart';
part 'city_directory.dart';
part 'localby_ui.dart';
part 'post_ai.dart';
part 'post_radius.dart';
part 'posting_area.dart';
part 'community.dart';
part 'chat_bubbles.dart';
part 'legal_policies.dart';
part 'helping.dart';
part 'december.dart';
part 'invite.dart';
part 'polished_ui.dart';
part 'push_notifications.dart';
part 'quick_reply.dart';
part 'location_picker.dart';
part 'auth_brand_update.dart';
part 'evening_update.dart';
part 'display_names.dart';

const brand = Color(0xFF082747);
const gold = Color(0xFFFFB800);
const _homeLight = Color(0xFFEAF3FF);
const _homeSecondary = Color(0xFF52677D);
const amberInk = Color(0xFF9A4D00);
const canvas = Color(0xFFFAFAFC);
const _postBackground = Color(0xFFF1F5F9);
const learnTeach = 'Learn & Teach';
const postTypes = <String>['Local Help', 'Services', letsGo, learnTeach];
const tagline = 'Where people help people.';

const questionCategories = <String>[
  'General', 'Local Help', 'Services', 'Recommendations', 'Housing & Rent',
  'Travel & Transport', 'Food & Dining', 'Jobs & Career', 'Lost & Found',
  "Let's Go", 'Sports', 'Rides', 'Health & Wellness', 'Technology', 'Other', learnTeach,
];
const letsGo = "Let's Go";
const activityCategories = <String>[letsGo, 'Sports', 'Rides'];
// Search All Feed and the four community categories; never search private replies.
bool feedSearchAvailable(String category, {required bool mineOnly}) =>
    !mineOnly && (category == 'All' || postTypes.contains(category));

bool matchesPostKeyword(Map<String, dynamic> data, String keyword) {
  final query = keyword.trim().toLowerCase();
  if (query.isEmpty) return true;
  final body = [data['text'], data['topic'], data['customTopic']]
      .whereType<String>().join(' ').toLowerCase();
  return query.split(RegExp(r'\s+')).every((word) => body.contains(word));
}
bool isActivity(Object? value) => activityCategories.contains(value);
bool matchesFeedCategory(String selected, Object? value) => selected == 'All' || (selected == letsGo ? isActivity(value) : selected == value);
String categoryLabel(Object? value) => value == learnTeach ? learnTeach : value == 'Buy & Sell' ? 'Buy & Sell (legacy)' : questionCategories.contains(value) ? value as String : 'Unclassified';
IconData categoryIcon(String value) => switch (value) {
  'General' => Icons.forum_outlined, 'Local Help' => Icons.volunteer_activism_outlined,
  'Services' => Icons.handyman_outlined, 'Recommendations' => Icons.star_outline,
  'Housing & Rent' => Icons.home_outlined, 'Travel & Transport' => Icons.directions_bus_outlined,
  'Food & Dining' => Icons.restaurant_outlined, 'Jobs & Career' => Icons.work_outline,
  'Lost & Found' => Icons.search, 'Sports' => Icons.sports_soccer, 'Rides' => Icons.directions_bike,
  'Health & Wellness' => Icons.favorite_border, 'Technology' => Icons.laptop_mac,
  learnTeach => Icons.school_outlined, letsGo => Icons.groups_outlined, 'All' => Icons.apps, _ => Icons.more_horiz,
};
Color categoryColor(String value) => switch (value) {
  'Housing & Rent' || 'Travel & Transport' || 'Jobs & Career' => const Color(0xFFAD570D),
  'Food & Dining' || 'Local Help' => const Color(0xFF137B49),
  'Health & Wellness' || 'Lost & Found' => const Color(0xFFB53C53),
  learnTeach || 'Technology' || 'Services' => const Color(0xFF2366BC),
  _ => const Color(0xFF234D70),
};
class CategoryTag extends StatelessWidget {
  const CategoryTag({super.key, required this.value});
  final String value;
  @override
  Widget build(BuildContext context) {
    final color = categoryColor(value);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: value == 'Local Help' ? const Color(0xffe5f6ed) : color.withAlpha(22), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(categoryIcon(value), size: 14, color: color),
        const SizedBox(width: 5), Flexible(child: Text(value, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)))]));
  }
}


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await _initializeQuickReply();
    runApp(const LucalbyApp());
  } catch (error) {
    debugPrint(error.runtimeType.toString());
    runApp(MaterialApp(home: Scaffold(body: Center(child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text('Could not start Localby. Please reopen the app.'),
    )))));
  }
}

bool containsAbuse(String input) {
  final pattern = RegExp(r'\b(fuck(ing|er)?|motherfucker|bitch|asshole|ch[u*]+t[iy]+[iy]*a|chutia|m[aa]+d[ae]rcho+d|b[ae]h?[e]*ncho+d|bho+sdi[kw][ae]?(la|le)?|gaa?nd|gaa?ndu|randi|bsdk|bhosdike|bhosdiki|bhosda|bhosdi|lod[aeu]|lawd[aeu]|laud[aeu]|lund|l[ou]nd|chut|chutiye|madarchod|behenchod|bhenchod|b[. _-]*s[. _-]*d[. _-]*k)\b|चूतिया|मादरचोद|बहनचोद|भोसड़ी|गांड|गांडू|लंड|लौड़ा|भोसड़ा', caseSensitive: false);
  final lower = input.toLowerCase();
  final normalized = lower.replaceAll('0', 'o').replaceAll('1', 'i').replaceAll('3', 'e').replaceAll('4', 'a').replaceAll('5', 's').replaceAll('@', 'a').replaceAll(RegExp(r'[.*_\-]'), '');
  return pattern.hasMatch(lower) || pattern.hasMatch(normalized);
}
bool safeNeighborhood(String value) => value.isNotEmpty && value.length<=60 && !RegExp(r'\d{5,}|\d+\.\d+|^[0-9]+$|\b(?:house|flat|plot|door)\s*(?:no\.?\s*)?[0-9]',caseSensitive:false).hasMatch(value);
String clean(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');
String cityKey(String city) {
  final key = clean(city).toLowerCase();
  return key == 'gurgaon' ? 'gurugram' : key;
}
String areaKey(String area) => clean(area).toLowerCase().replaceAllMapped(
  RegExp(r'\bsector[\s-]*(\d+)\b'), (m) => 'sector ${m[1]}',
);
String locationKey(String city, String area) =>
    '${Uri.encodeComponent(cityKey(city))}|${Uri.encodeComponent(areaKey(area))}';

String errorText(Object error) {
  if (error is _SafetyError) return error.message;
  if (error is FirebaseException) {
    debugPrint('Localby: ${error.code}');
    if (error.code == 'network-request-failed' || error.code == 'unavailable' || error.code == 'deadline-exceeded') {
      return _networkNotice;
    }
    if (error.code == 'permission-denied') return 'Action unavailable. Refresh and try again.';
    if (error is FirebaseAuthException) return error.message ?? 'Please check your sign-in details.';
    return 'Could not complete this request. Please try again.';
  }
  if (error is TimeoutException) return 'Request timed out. Please try again.';
  if (error.toString().startsWith('Exception: ') && !error.toString().contains('firebase')) {
    return error.toString().substring(11);
  }
  return 'Something went wrong. Please try again.';
}
const _networkNotice = 'Connection interrupted. Please check your internet and retry.';
DateTime? _lastNetworkNotice;
void message(BuildContext context, String text) {
  if (!context.mounted) return;
  if (text == _networkNotice) {
    final now = DateTime.now();
    if (_lastNetworkNotice != null && now.difference(_lastNetworkNotice!) < const Duration(seconds: 20)) return;
    _lastNetworkNotice = now;
  }
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

// One shared bottom bar for Home, My Posts, My Alerts and Profile.
// The Post destination launches the existing composer, rather than a new tab.
class LocalbyBottomNavigation extends StatelessWidget {
  const LocalbyBottomNavigation({super.key, required this.selectedIndex, required this.onSelected, this.compact = false, this.noticeUid, this.composing = false});
  final String? noticeUid;
  final bool composing;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: const Color(0xFFD9E4F0)),
          boxShadow: const [
            BoxShadow(color: Color(0x21082747), blurRadius: 17, offset: Offset(0, 2)),
            BoxShadow(color: Color(0x0C082747), blurRadius: 5, offset: Offset(0, -2)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          // The outer SafeArea handles the system navigation inset. Do not
          // inherit the status-bar padding inside this bottom-only widget.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            removeBottom: true,
            child: SizedBox(
              height: compact ? 56 : 62,
              child: Row(children: [
                for (final i in composing ? const [0,1,3,4] : const [0,1,2,3,4])
                  Expanded(flex: composing ? 1 : const [18,21,16,27,18][i], child: Semantics(
                    selected: selectedIndex == i, button: true,
                    child: Material(color: Colors.white, child: InkWell(
                      onTap: () => onSelected(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(height: 35, width: 58, alignment: Alignment.center,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
                            color: selectedIndex == i ? _lightGold : Colors.transparent),
                          child: i == 2 ? Container(
                            width: 34, height: 34,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: _homeActionGold,
                              boxShadow:[BoxShadow(color: Color(0x42FFB800), blurRadius: 9, offset:Offset(0,2))]),
                            child: const Icon(Icons.add_rounded, size: 27, color: _goldInk),
                          ) :
                          Icon((selectedIndex == i
                              ? const [Icons.home, Icons.article, Icons.add_circle, Icons.bookmark, Icons.person]
                              : const [Icons.home_outlined, Icons.article_outlined, Icons.add_circle, Icons.bookmark_border, Icons.person_outline])[i],
                              color: selectedIndex == i ? _goldInk : brand, size: 25)),
                        const SizedBox(height: 2),
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(
                          const ['Home','My Posts','Post','Saved Posts','Profile'][i],
                          maxLines: 1, softWrap: false,
                          style: const TextStyle(fontFamily: PostTypeStyle.family, fontSize: 12, color: brand, fontWeight: FontWeight.w600)))),
                      ]),
                    )),
                  )),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}

class _UnreadAlertIcon extends StatefulWidget {
  const _UnreadAlertIcon({required this.uid, required this.selected});
  final String? uid;
  final bool selected;
  @override State<_UnreadAlertIcon> createState() => _UnreadAlertIconState();
}
class _UnreadAlertIconState extends State<_UnreadAlertIcon> {
  @override Widget build(BuildContext context)=>ValueListenableBuilder<(String,int)>(
    valueListenable:_badgeState,builder:(context,state,_){
      final count=state.$1==widget.uid?state.$2:0;
      final icon = Icon(widget.selected ? Icons.notifications_rounded : Icons.notifications_none_rounded, color: Colors.white, size: 25);
      return SizedBox(width: 42, height: 32, child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          icon,
          if (count > 0)
            Positioned(top: 0, right: 0, child: Container(
              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
              padding: const EdgeInsets.symmetric(horizontal: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFC62828),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.3),
              ),
              child: Text(count >= 50 ? '50+' : '$count',
                style: const TextStyle(color: Colors.white, fontSize: 10,
                  fontWeight: FontWeight.w700, height: 1.1)),
            )),
        ],
      ));
    },
  );
}

// The authenticated app owns one nested navigator. Page pushes stay inside
// this frame, so the existing bottom navigation is never covered by a page.
_LocalbyShellState? _activeLocalbyShell;

class _LocalbyKeyboardScope extends InheritedWidget {
  const _LocalbyKeyboardScope({required this.open, required super.child});
  final bool open;
  @override
  bool updateShouldNotify(_LocalbyKeyboardScope oldWidget) => open != oldWidget.open;
}

bool _localbyKeyboardOpen(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_LocalbyKeyboardScope>()?.open ??
    (MediaQuery.viewInsetsOf(context).bottom > 0);

class _LocalbyShell extends StatefulWidget {
  const _LocalbyShell({super.key, required this.user});
  final User user;
  @override
  State<_LocalbyShell> createState() => _LocalbyShellState();
}

class _LocalbyShellState extends State<_LocalbyShell> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _feed = GlobalKey<_FeedPageState>();
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _activeLocalbyShell = this;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (identical(_activeLocalbyShell, this)) _activeLocalbyShell = null;
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  void _selectTab(int index) {
    final navigator = _navigator.currentState;
    final feed = _feed.currentState;
    if (navigator == null || feed == null || !feed.mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // Invalidate any pending multi-step compose/navigation flow before popping.
    if (index == 2 && feed._checkingGeneration == feed._navigationGeneration) return;
    feed._navigationGeneration++;
    navigator.popUntil((route) => route.isFirst);
    feed.selectTab(index);
  }

  void _tabChanged(int index) {
    if (mounted && _selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final view = View.of(context);
    final keyboard = math.max(media.viewInsets.bottom, view.viewInsets.bottom / view.devicePixelRatio);
    // Reserve keyboard height once, outside the navigator. Child Scaffolds
    // must not subtract it again. Hide navigation while the keyboard is open.
    final innerMedia = media.copyWith(
      viewInsets: media.viewInsets.copyWith(bottom: 0),
      padding: media.padding.copyWith(bottom: 0),
      viewPadding: media.viewPadding.copyWith(bottom: 0),
    );
    return Material(
      color: canvas,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(children: [
          Expanded(child: _LocalbyKeyboardScope(open: keyboard > 0,
            child: MediaQuery(data: innerMedia,
              child: NavigatorPopHandler<Object?>(
                onPopWithResult: (result) {
                  final navigator = _navigator.currentState;
                  if (navigator != null && navigator.canPop()) {
                    navigator.pop(result);
                  }
                },
                child: Navigator(
                  key: _navigator,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => FeedPage(key: _feed, user: widget.user,
                      onTabChanged: _tabChanged),
                  ),
                ),
              ),
            ),
          )),
          if (keyboard == 0)
            LocalbyBottomNavigation(selectedIndex: _selectedIndex,
              onSelected: _selectTab, noticeUid: widget.user.uid),
        ]),
      ),
    );
  }
}

class LucalbyApp extends StatelessWidget {
  const LucalbyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Localby', debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: pushMessenger,
    navigatorKey: pushNavigator,
    builder: (context, child) => LocalbyUpdateMonitor(navigatorKey: pushNavigator, child: _NetworkView(child: child!)),
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: brand).copyWith(primary: brand, secondary: amberInk, secondaryContainer: const Color(0xFFFFE9B2), onSecondaryContainer: brand),
      scaffoldBackgroundColor: canvas,
      appBarTheme: const AppBarTheme(backgroundColor: brand, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, elevation: 0, titleTextStyle: TextStyle(fontSize: 20,fontWeight: FontWeight.w700,color: Colors.white)),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: amberInk, foregroundColor: Colors.white, minimumSize: const Size(0,48),shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),textStyle: const TextStyle(fontSize: 14,fontWeight: FontWeight.w700))),
      navigationBarTheme: const NavigationBarThemeData(indicatorColor: Color(0xFFFFE9B2), elevation: 0, labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),borderSide: const BorderSide(color: Color(0xFFD7E0E9))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),borderSide: const BorderSide(color: brand,width: 1.6))),
    ),
    home: const AuthGate(),
  );
}

class Area {
  const Area(this.city, this.name, {this.point});
  final maps.LatLng? point;
  final String city, name;
  String get key => locationKey(city, name);
  String get label => name.isEmpty ? city : '$name, $city';
}

CollectionReference<Map<String, dynamic>> questionsFor(Area area) => FirebaseFirestore.instance
  .collection('lucalby_areas').doc(area.key).collection('questions');
String authorName(User user) {
  final name = clean(user.displayName ?? '');
  return name.isEmpty ? 'Community member' : name;
}
String dateLabel(dynamic value) {
  if (value is! Timestamp) return 'Sending…';
  final date = value.toDate().toLocal();
  return '${date.day}/${date.month}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

String replyTimeLabel(dynamic value, {DateTime? now}) {
  if (value is! Timestamp) return 'Sending…';
  final date = value.toDate().toLocal();
  final age = (now ?? DateTime.now()).difference(date);
  if (age.inMinutes < 1) return 'Just now';
  if (age.inHours < 1) return '${age.inMinutes} min ago';
  if (age.inDays < 1) return '${age.inHours} ${age.inHours == 1 ? 'hour' : 'hours'} ago';
  if (age.inDays < 7) return '${age.inDays} ${age.inDays == 1 ? 'day' : 'days'} ago';
  return '${date.day}/${date.month}/${date.year}';
}

const _homeControlSize = 13.0;
const _citywideRadiusKm = 15;
const _lightGold = Color(0xFFFFF0BC);
const _borderGold = Color(0xFFD4A017);
const _goldInk = Color(0xFF081B29);
const feedFilterLabelStyle = TextStyle(
  fontFamily: PostTypeStyle.family, fontSize: _homeControlSize, letterSpacing: 0,
  height: 1.25, fontWeight: FontWeight.w600,
);

// Use the original post path, never the viewer's current GPS or profile city.
String myPostLocation(String? areaId) {
  if (areaId == null) return '';
  final parts = areaId.split('|');
  if (parts.length != 2) return _postCity(areaId);
  String decode(String part) {
    try {
      return clean(Uri.decodeComponent(part));
    } on FormatException {
      return '';
    } on ArgumentError {
      return '';
    }
  }
  String display(String part) {
    const acronyms = {'dlf','huda','hsr','ncr','gk','bkc','mg','imt','mcd','dda','it','iit','aiims','ii','iii','iv','vi','vii','viii','ix','xi','xii'};
    return part.replaceAllMapped(RegExp(r'[a-zA-Z]+'), (match) {
      final token = match[0]!.toLowerCase();
      return acronyms.contains(token) ? token.toUpperCase() :
          token[0].toUpperCase() + token.substring(1);
    });
  }
  final rawCity = decode(parts.first);
  final area = decode(parts.last);
  final city = cityKey(rawCity) == 'gurugram' ? 'Gurugram'
      : _postCityNames[cityKey(rawCity)] ?? display(rawCity);
  if (area.isEmpty || cityKey(area) == cityKey(rawCity)) return city;
  final label = display(area);
  if (city.isEmpty || cityKey(area.split(',').last) == cityKey(rawCity)) return label;
  return '$label, $city';
}

String _cityTitle(String city)=>feedCityGroup(city)=='gurugram'?'Gurugram':city;
String areaHeading(Area target, {required bool citywide, required bool nearby}) =>
    citywide ? 'Posts Across City'
    : nearby ? 'Posts within 1.5 km of ${target.name}' : 'Posts in ${target.name}';


BoxDecoration _tabGlow(bool selected)=>BoxDecoration(gradient:RadialGradient(
 radius:.47, center:const Alignment(0,-.05),
 colors:selected? const [Color(0x46FFB800),Color(0x2EFFB800),Color(0x0EFFB800),Color(0x00FFB800)]:
 const [Color(0x7A225F90),Color(0x52225F90),Color(0x19225F90),Color(0x00225F90)],
 stops:const [0,.35,.72,1]));

class ExploreAreaStrip extends StatelessWidget {
  const ExploreAreaStrip({super.key, required this.selected, required this.onSelect, this.cityOnly = false});
  final int selected;
  final ValueChanged<int> onSelect;
  final bool cityOnly;
  static const options = [('This Area', Icons.home_outlined), ('Near Me', Icons.my_location), ('Citywide', Icons.apartment_outlined)];

  Widget _tab(int i) {
    final (name, icon) = options[i];
    final active = selected == i;
    final enabled = !cityOnly || i == 2;
    final color = active ? _panelGold : enabled ? const Color(0xFFF2F7FC) : Colors.white54;
    return Expanded(child: Semantics(
      key: ValueKey('area-filter-$name'),
      button: true, selected: active, enabled: enabled,
      hint: i == 1 ? 'Within 1.5 km of the chosen area' : null,
      child: Ink(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: enabled ? () => onSelect(i) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 7, 3, 6),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: color, size: 23),
              const SizedBox(height: 3),
              Text(name, textAlign: TextAlign.center,
                  style: areaLabelStyle.copyWith(fontFamily: PostTypeStyle.family, color: color, fontSize: _homeControlSize)),
              const SizedBox(height: 4),
              Container(
                key: ValueKey('underline-$name'), width: 60, height: 2.5,
                decoration: BoxDecoration(
                  gradient: active ? const LinearGradient(colors: [
                    Color(0xFFFFC43B), Color(0xFFFFE794), Color(0xFFFFC43B),
                  ]) : null,
                  borderRadius: BorderRadius.circular(4)),
              ),
            ]),
          ),
        ),
      ),
    ));
  }

  Widget _separator() => const Center(
    child: SizedBox(width: _DistanceLights.dividerWidth, height: 42),
  );

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DistanceLights(selected, Directionality.of(context)),
    child: Padding(
      padding: _DistanceLights.insets,
      child: Material(
        type: MaterialType.transparency,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) _separator(),
              _tab(i),
            ],
          ],
        )),
      ),
    ),
  );
}

class _DistanceLights extends CustomPainter {
  const _DistanceLights(this.selected, this.direction);
  final int selected;
  final ui.TextDirection direction;

  static const insets = EdgeInsets.fromLTRB(14, 8, 14, 15);
  static const dividerWidth = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final row = insets.deflateRect(Offset.zero & size);
    final tabWidth = (row.width - 2 * dividerWidth) / 3;
    if (tabWidth <= 0 || row.height <= 0) return;
    final step = tabWidth + dividerWidth;
    final y = row.center.dy;
    final radius = math.min(tabWidth * .46, row.height * .75);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // Feather the light to transparent before the next tab.
    for (var i = 0; i < 3; i++) {
      final center = Offset(row.left + tabWidth / 2 + i * step, y - 2);
      final tab = direction == ui.TextDirection.rtl ? 2 - i : i;
      final colors = tab == selected
          ? const [
              Color(0x45FFBD36), Color(0x2FFFBD36),
              Color(0x10FFBD36), Color(0x00FFBD36),
            ]
          : const [
              Color(0x333CA6E2), Color(0x213CA6E2),
              Color(0x093CA6E2), Color(0x003CA6E2),
            ];
      final light = Paint()
        ..shader = ui.Gradient.radial(center, radius, colors, const [0, .3, .68, 1]);
      canvas.drawCircle(center, radius, light);
    }

    for (var i = 1; i <= 2; i++) {
      final x = row.left + step * i - dividerWidth / 2;
      final center = Offset(x, y);
      final half = math.min(24.0, row.height * .42);
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(4.5, half);
      canvas.drawCircle(Offset.zero, 1, Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 1,
          const [Color(0x85E9F5FF), Color(0x42BDD9FF), Color(0x00A9CCFF)],
          const [0, .31, 1],
        ));
      canvas.restore();

      final top = center - Offset(0, half);
      final bottom = center + Offset(0, half);
      final line = Paint()
        ..strokeWidth = 1.0
        ..shader = ui.Gradient.linear(top, bottom,
          const [
            Color(0x00BCD5FF), Color(0x78C1D8F8), Color(0xFFFFFFFF),
            Color(0xFFFFFFFF), Color(0x78C1D8F8), Color(0x00BCD5FF),
          ],
          const [0, .23, .46, .54, .77, 1],
        );
      canvas.drawLine(top, bottom, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DistanceLights oldDelegate) =>
      selected != oldDelegate.selected || direction != oldDelegate.direction;
}

const areaSelectionGold = gold;
const areaLabelStyle = feedFilterLabelStyle;

const _panelGold = Color(0xFFFFD15C);
const _homeActionGold = Color(0xFFF4C430);
const _homeLabelLeft = 14.0;
const _categoryInset = 9.0;
const _homeLabel = TextStyle(
  inherit: false,
  fontFamily: PostTypeStyle.family, color: Color(0xFFE6EDF3), fontSize: 13, height: 1.25,
  fontWeight: FontWeight.w500, letterSpacing: 0,
);

Widget _alignedHomeLabel(String value, {Color? color, FontWeight? weight}) {
  final style = _homeLabel.copyWith(color: color, fontWeight: weight);
  return Align(
    alignment: Alignment.centerLeft,
    child: Text(value,
      textAlign: TextAlign.left,
      style: style,
      strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
    ),
  );
}

class _LocationName extends StatelessWidget {
  const _LocationName(this.address, {required this.enabled});

  final String address;
  final bool enabled;

  void _showFullAddress(BuildContext context, String label) {
    // The feed has a nested navigator. Anchor and blur in the root overlay
    // so the app bar and bottom navigation are covered as well.
    final box = context.findRenderObject();
    final overlay = Navigator.of(context, rootNavigator: true).overlay?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || overlay is! RenderBox) return;
    final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;

    showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x40051A32),
      transitionDuration: const Duration(milliseconds: 160),
      transitionBuilder: (_, animation, secondary, child) {
        final blur = 3.0 * animation.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Leave taps outside the bubble to the dismissible modal barrier.
            IgnorePointer(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: const SizedBox.expand(),
              ),
            ),
            FadeTransition(opacity: animation, child: child),
          ],
        );
      },
      pageBuilder: (dialog, animation, secondary) {
        final media = MediaQuery.of(dialog);
        return LayoutBuilder(
          builder: (context, bounds) {
            final left = media.padding.left + 12.0;
            final right = media.padding.right + 12.0;
            final width = bounds.maxWidth - left - right;
            const fontSize = 16.0;
            final bodyHeight = math.max(46.0, media.textScaler.scale(fontSize) * 1.25 + 16.0);
            const tip = 7.0;
            final height = bodyHeight + tip;
            final minTop = media.padding.top + 4.0;
            final maxTop = math.max(
              minTop,
              bounds.maxHeight - media.padding.bottom - media.viewInsets.bottom - height - 4.0,
            );
            final above = rect.top - height - 2.0;
            // Point up to the address unless the bottom edge would clip the popup.
            final below = rect.bottom + 2.0 <= maxTop || above < minTop;
            final top = (below ? rect.bottom + 2.0 : above).clamp(minTop, maxTop).toDouble();
            final pointer = (rect.left + rect.width * .25 - left)
                .clamp(20.0, math.max(20.0, width - 20.0))
                .toDouble();
            return Stack(
              children: [
                Positioned(
                  left: left,
                  right: right,
                  top: top,
                  height: height,
                  child: CustomPaint(
                    painter: _FeedAddressBubble(pointer, below, tip),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(10, below ? tip : 0, 10, below ? 0 : tip),
                      child: Row(
                        children: [
                          const Icon(Icons.location_on_outlined, color: _panelGold, size: 18),
                          const SizedBox(width: 6),
                          Expanded(
                            child: SingleChildScrollView(
                              primary: false,
                              scrollDirection: Axis.horizontal,
                              child: Text(
                                label,
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  inherit: false,
                                  fontFamily: PostTypeStyle.family,
                                  fontSize: fontSize,
                                  height: 1.25,
                                  letterSpacing: 0,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = address.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    final VoidCallback? preview = enabled && label.isNotEmpty
        ? () => _showFullAddress(context, label)
        : null;
    const divider = SizedBox(
      height: 1,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0xE6FFCE58),
              Color(0xFAFFE598),
              Color(0xFFFFF6D2),
              Color(0xF5FFDE85),
              Color(0xABFFCF62),
              Color(0x00FFCF62),
            ],
            stops: [0, .22, .34, .44, .64, 1],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: preview != null,
      onTap: preview,
      label: label,
      hint: preview == null ? null : 'Show full address',
      excludeSemantics: true,
      child: InkWell(
        onTap: preview,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          children: [
            divider,
            Expanded(
              child: Row(
                children: [
                  const Icon(Icons.location_on_outlined, color: _panelGold, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: PostTypeStyle.family,
                        color: _panelGold,
                        fontSize: 16,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            divider,
          ],
        ),
      ),
    );
  }
}

// Paint the outline and pointer as a single continuous contour.
class _FeedAddressBubble extends CustomPainter {
  const _FeedAddressBubble(this.pointer, this.below, this.tip);
  final double pointer;
  final bool below;
  final double tip;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (below) {
      canvas.translate(0, size.height);
      canvas.scale(1, -1);
    }
    final w = size.width;
    final h = size.height - tip;
    const r = 10.0;
    final path = ui.Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(pointer + tip, h)
      ..lineTo(pointer, h + tip)
      ..lineTo(pointer - tip, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
    canvas.drawShadow(path, const Color(0x99031329), 5, false);
    canvas.drawPath(path, Paint()..color = const Color(0xFF071E3B));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFDA70)
        ..style = ui.PaintingStyle.stroke
        ..strokeJoin = ui.StrokeJoin.round
        ..strokeWidth = 1.3,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FeedAddressBubble oldDelegate) =>
      pointer != oldDelegate.pointer || below != oldDelegate.below || tip != oldDelegate.tip;
}

class FeedLocationRow extends StatelessWidget {
  const FeedLocationRow({
    super.key,
    required this.address,
    required this.onChange,
    required this.radiusKm,
  });
  final String address;
  final VoidCallback? onChange;
  final num radiusKm;

  @override
  Widget build(BuildContext context) {
    final range = 'Within $radiusKm km';
    const lineHeight = 15 / _homeControlSize;
    final textHeight = MediaQuery.textScalerOf(context).scale(_homeControlSize);
    final rowHeight = math.max(42.0, textHeight * lineHeight * 2 + 12);
    final change = Semantics(
      button: true,
      enabled: onChange != null,
      onTap: onChange,
      label: 'Update Location',
      excludeSemantics: true,
      child: InkWell(
        onTap: onChange,
        borderRadius: BorderRadius.circular(12),
        child: CustomPaint(
          foregroundPainter: const _HomeGoldBorder(12),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x19D1EBFF), Color(0x090E344E)],
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(size: Size.square(18), painter: _HomeTargetPin()),
                  SizedBox(width: 6),
                  Text(
                    'Update\nLocation',
                    maxLines: 2,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: PostTypeStyle.family,
                      color: _panelGold,
                      fontSize: _homeControlSize,
                      height: lineHeight,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Material(
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _alignedHomeLabel('Connect with people in'),
          const SizedBox(height: 10),
          SizedBox(
            height: rowHeight,
            child: LayoutBuilder(
              builder: (context, bounds) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _LocationName(address, enabled: onChange != null)),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: bounds.maxWidth * .44),
                    child: change,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _alignedHomeLabel('Filter by distance ($range)'),
        ],
      ),
    );
  }
}

class FeedPage extends StatefulWidget {
  const FeedPage({super.key, required this.user, this.onTabChanged});
  final User user;
  final ValueChanged<int>? onTabChanged;
  @override
  State<FeedPage> createState() => _FeedPageState();
}
class _FeedPageState extends State<FeedPage> {
  // Keep the owner's avatar subscription alive independently of feed/header rebuilds.
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _homeProfileSubscription;
  int _homeAvatar = 0;
  bool _homeAvatarResolved = false;
  String get _homeAvatarCacheKey => '${prefix}home_avatar';

  Future<void> _restoreHomeAvatar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = _sharedAvatarIndex(prefs.getInt(_homeAvatarCacheKey));
      if (mounted && !_homeAvatarResolved && cached != null) {
        setState(() => _homeAvatar = cached);
      }
    } catch (_) { /* The live profile remains the source of truth. */ }
  }

  Future<void> _cacheHomeAvatar(int index) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && _homeAvatar == index) {
        await prefs.setInt(_homeAvatarCacheKey, index);
      }
    } catch (_) { /* A cache failure must not block the feed. */ }
  }

  void _watchHomeAvatar() {
    unawaited(_restoreHomeAvatar());
    _homeProfileSubscription = profileRef(widget.user.uid)
        .snapshots(includeMetadataChanges: true).listen((snapshot) {
      if (!mounted) return;
      final saved = _sharedAvatarIndex(snapshot.data()?['avatar']);
      // An empty offline snapshot must not erase a previously saved avatar.
      if (saved == null && snapshot.metadata.isFromCache) return;
      final next = saved ?? 0;
      _homeAvatarResolved = true;
      if (_homeAvatar != next) setState(() => _homeAvatar = next);
      unawaited(_cacheHomeAvatar(next));
    }, onError: (Object error) {
      debugPrint('Localby home avatar listener: $error');
    });
  }
  int _areaRevision = 0;
  Area? area;
  bool loadingArea = true;
  bool locating = false;
  bool mineOnly = false;
  bool allAreas = false;
  Area? browseArea;
  bool nearbySelected = false;
  num get _feedRadiusKm => allAreas ? _citywideRadiusKm : nearbySelected ? 1.5 : 0.5;
  Area browsing(Area home) => browseArea ?? home;

  void setAreaFilter({bool all = false, Area? other, bool nearby = false}) {
    setState(() {
      allAreas = all;
      browseArea = other;
      nearbySelected = nearby;
      feedCursors.clear();
      window = 15;
    });
  }

  void _filterPosts(int index) {
    if (locating || loadingArea) return;
    setAreaFilter(all: index == 2, other: browseArea, nearby: index == 1);
  }

  Future<void> exploreLocation(Area home) async {
    if (locating || loadingArea) return;
    final chosen = await showModalBottomSheet<Area>(
      context: context, isScrollControlled: true, useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => BrowsePostsSheet(current: browseArea ?? home),
    );
    if (!mounted || chosen == null) return;
    setAreaFilter(all: chosen.name.isEmpty, other: identical(chosen, home) ? null : chosen);
  }
  final Set<String> blockedMembers = {};
  StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? blockSubscription;
  Timer? _expiryTimer;
  String lessonFilter='All Posts';
  int window=15;
  bool get narrow => category==learnTeach && lessonFilter!='All Posts';
  int get pageSize => narrow||_feedKeyword.isNotEmpty?50:window;
  final pulls=PullLock();
  Completer<void>? serverReady;
  Future<void> refreshPosts()=>pulls.run(()async{
    final ready=Completer<void>();
    setState((){feedCursors.clear(); window=15;_lastFeedStream=null;serverReady=ready;});
    try {await ready.future.timeout(const Duration(seconds:18));}
    catch(_){if(mounted)message(context,'Refresh failed. Check your connection and pull again.');}
    finally {if(identical(serverReady,ready))serverReady=null;}
  });
  void _retryFeed() { if (mounted) setState(() { _lastFeedStream = null; }); }
  @override void dispose(){_alertRefreshTimer?.cancel();_zoneGeneration++;_reconnected.removeListener(_retryFeed);_homeProfileSubscription?.cancel();_expiryTimer?.cancel();blockSubscription?.cancel();_feedSearchController.dispose();_feedSearchFocus.dispose();pushDetach(widget.user.uid);super.dispose();}
  String category = 'All';
  final List<DocumentSnapshot<Map<String, dynamic>>> feedCursors = [];
  final _feedSearchController = TextEditingController();
  final _feedSearchFocus = FocusNode();
  bool _feedSearchOpen = false;
  String _feedSearchText = '';
  bool get _canSearchFeed => feedSearchAvailable(category, mineOnly: mineOnly);
  String get _feedKeyword => _canSearchFeed && _feedSearchOpen ? _feedSearchText.trim() : '';

  void _resetFeedSearch() {
    _feedSearchFocus.unfocus();
    _feedSearchOpen = false;
    _feedSearchText = '';
    _feedSearchController.clear();
  }

  void _toggleFeedSearch() {
    if (!_canSearchFeed) return;
    setState(() {
      if (_feedSearchOpen) {
        _resetFeedSearch();
      } else {
        _feedSearchOpen = true;
      }
    });
  }

  void changeCategory(String value) => setState(() {
    if (category != value) { _resetFeedSearch(); lessonFilter='All Posts'; }
    category = value;
    feedCursors.clear(); window=15;
  });

  Widget _keywordSearchField() => Padding(
    padding: const EdgeInsets.only(top: 9, bottom: 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        key: const ValueKey('feed-keyword-search'),
        controller: _feedSearchController,
        focusNode: _feedSearchFocus,
        autofocus: true,
        textInputAction: TextInputAction.search,
        maxLength: 100,
        onChanged: (value) => setState(() => _feedSearchText = value),
        onSubmitted: (_) => _feedSearchFocus.unfocus(),
        decoration: InputDecoration(
          labelText: 'Search Posts',
          hintText: 'Search post keyword',
          hintStyle: const TextStyle(fontSize: 14, color: Colors.black54),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          counterText: '',
          filled: true,
          fillColor: Colors.white,
          prefixIcon: const Icon(Icons.search_rounded, color: brand),
          suffixIcon: IconButton(
            tooltip: 'Clear search and close',
            onPressed: _toggleFeedSearch,
            icon: const Icon(Icons.close_rounded, color: amberInk),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFDCE2E9))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFDCE2E9))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: gold, width: 1.5)),
        ),
      ),
      const SizedBox(height: 5),
      const Text('Find posts containing the words you enter.',
        style: TextStyle(fontSize: 11, color: _homeSecondary)),
    ]),
  );
  Query<Map<String, dynamic>> feedQuery(Area selected) {
    final Query<Map<String, dynamic>> source = mineOnly || allAreas
        ? FirebaseFirestore.instance.collectionGroup('questions')
        : questionsFor(browsing(selected));
    Query<Map<String, dynamic>> q = mineOnly
        ? source.where('uid', isEqualTo: widget.user.uid)
        : source.where('status', isEqualTo: 'approved');
    if (category == letsGo) { q = q.where('category', whereIn: activityCategories); } else if (category != 'All') { q = q.where('category', isEqualTo: category); }
    q = q.orderBy('createdAt', descending: true);
    if (feedCursors.isNotEmpty) q = q.startAfterDocument(feedCursors.last);
    return q.limit(pageSize);
  }
  String get prefix => 'lucalby_${widget.user.uid}_';
  @override
  void initState() { super.initState(); _reconnected.addListener(_retryFeed); _watchHomeAvatar(); _expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) { if (mounted && mineOnly) setState(() {}); }); pushAttach(widget.user.uid); unawaited(_syncOwnDisplayName(widget.user)); restoreArea(); blockSubscription=blocksFor(widget.user.uid).limit(100).snapshots().listen((s){if(mounted)setState((){blockedMembers..clear()..addAll(s.docs.map((d)=>d.id));});},onError:(Object e){if(mounted)message(context,errorText(e));}); }
  Timer? _alertRefreshTimer;
  bool _alertRefreshing=false;
  void _startAlertRefresh() {
    _alertRefreshTimer?.cancel();
    unawaited(_refreshSavedAlerts());
    // Refresh on restore or location change, not on a periodic timer.
  }
  Future<void> _refreshSavedAlerts() async {
    final selected=area;
    if(!mounted||selected==null||_alertRefreshing)return;
    _alertRefreshing=true;
    try{await _refreshAlertAreas(widget.user.uid,selected,_zoneGeneration);}
    finally{_alertRefreshing=false;}
  }
  Future<void> restoreArea() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final city = prefs.getString('${prefix}city');
      final name = prefs.getString('${prefix}area');
      if (!mounted) return;
      if (!needsWelcome(prefs.getBool('${prefix}welcome_pending'), city, name)
          && city != null && name != null) {
        final lat = prefs.getDouble('${prefix}latitude');
        final lng = prefs.getDouble('${prefix}longitude');
        final point = lat != null && lng != null && lat.isFinite && lng.isFinite && lat.abs() <= 90 && lng.abs() <= 180 ? maps.LatLng(lat, lng) : null;
        setState(() { area = Area(city, name, point: point); loadingArea = false; });
        _startAlertRefresh();
      } else {
        setState(() => loadingArea = false);
      }
    } catch (e) { if (mounted) { setState(() => loadingArea = false); message(context, errorText(e)); } }
  }
  Future<void> saveArea(Area selection) async {
    if (!mounted) return;
    final uid = widget.user.uid;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
    final firstSelection = area == null;
    await saveWelcomeArea(prefs, uid, selection);
    _zoneGeneration++;
    await _syncZones(uid,selection.key,[selection.key],[selection.key]);
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
    setState(() {
      area = selection;
      _areaRevision++;
      _resetFeedSearch();
      category = 'All';
      allAreas = false;
      browseArea = null;
      nearbySelected = false;
      feedCursors.clear();
      window = 15;
      if (firstSelection) {
        activeTab = 0;
        mineOnly = false;
      }
    });
    _startAlertRefresh();
    if (firstSelection) widget.onTabChanged?.call(0);
    unawaited(pushSyncQuiet(widget.user.uid));
    try { final ref=publicMember(widget.user.uid); final d=(await ref.get()).data(); if(d?['discoverable']==true && (d?['city']!=cityKey(selection.city)||d?['area']!=areaKey(selection.name))){if(d?['profileVisible']==true){await ref.update({'discoverable':false,'city':'','area':''});}else if((d?['gender'] as String? ?? '').isEmpty){await ref.delete();}else{await ref.update({'discoverable':false,'city':'','area':'','publicBio':FieldValue.delete()});}if(mounted)message(context,'Nearby People visibility paused. Re-enable in privacy settings.');} }catch(e){if(mounted)message(context,'Could not refresh discovery privacy: ${errorText(e)}');} 
  }
  Future<Area?> confirmCurrentArea({required bool forPost}) async {
    if (!mounted || locating || loadingArea) return null;
    setState(() => locating = true);
    try {
      final selected = await Navigator.push<Area>(context, MaterialPageRoute(builder: (_) => ConfirmLocationPage(previous: area, forPost: forPost)));
      if (!mounted || selected == null) return null;
      await saveArea(selected);
      return mounted ? selected : null;
    } catch (e) {
      if (mounted) message(context, errorText(e));
      return null;
    } finally { if (mounted) setState(() => locating = false); }
  }
  Future<void> chooseArea() async { await confirmCurrentArea(forPost: false); }
  int? _checkingGeneration;

  void _showMyPosts() {
    setState(() {
      activeTab = 1;
      mineOnly = true;
      _resetFeedSearch();
      category = 'All';
      feedCursors.clear(); window=15;
    });
    widget.onTabChanged?.call(1);
  }

  Future<bool> _canStartPost(int generation) async {
    if (_checkingGeneration == generation) return false;
    _checkingGeneration = generation;
    try {
      final active = await _activeOwnedPosts(widget.user.uid).timeout(const Duration(seconds:15));
      if (!mounted || generation != _navigationGeneration ||
          ModalRoute.of(context)?.isCurrent != true) {
        return false;
      }
      if (active.length < 5) {
        return true;
      }
      final manage = await showActivePostLimit(context);
      if (mounted && generation == _navigationGeneration && manage == true) {
        _showMyPosts();
      }
      return false;
    } catch (e) {
      if (mounted && generation == _navigationGeneration) {
        message(context, errorText(e));
      }
      return false;
    } finally {
      if (_checkingGeneration == generation) _checkingGeneration = null;
    }
  }

  Future<void> ask() async {
    final generation = _navigationGeneration;
    if (!await _canStartPost(generation) || !mounted || generation != _navigationGeneration) return;
    await _openCheckedComposer(generation);
  }

  Future<void> _openCheckedComposer(int generation) async {
    if (!mounted || generation != _navigationGeneration) return;
    final submitted = await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(builder: (_) =>
      AskPage(area: browseArea ?? area, user: widget.user, avatar: _homeAvatar, onTab:selectTab)));
    if (!mounted || generation != _navigationGeneration || submitted == null) return;
    _showMyPosts();
    if (submitted) {
      message(context, 'Submitted for review. Check My Posts.');
    }
  }
  final Set<String> deletingQuestions = <String>{};

  Future<void> deleteQuestion(DocumentReference<Map<String, dynamic>> question) async {
    if (!mounted || deletingQuestions.contains(question.path)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text('This post will disappear from everyone’s feed, along with access to its replies. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || deletingQuestions.contains(question.path)) return;
    setState(() => deletingQuestions.add(question.path));
    try {
      await question.delete();
      if (mounted) message(context, 'Post deleted.');
    } catch (e) {
      if (mounted) message(context, errorText(e));
    } finally {
      if (mounted) setState(() => deletingQuestions.remove(question.path));
    }
  }

  Future<void> editQuestion(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data) async {
    if (!mounted || deletingQuestions.contains(ref.path) || data['uid'] != widget.user.uid) return;
    final generation = _navigationGeneration;
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EditQuestionPage(question: ref, user: widget.user, initialData: data)));
    if (!mounted || generation != _navigationGeneration || saved != true) return;
    setState(() { activeTab=1; mineOnly = true; _resetFeedSearch(); category = 'All'; feedCursors.clear(); window=15; });
    widget.onTabChanged?.call(1);
    message(context, 'Post updated. Under Review.');
  }

  int _navigationGeneration = 0;
  int activeTab=0;
  bool visitedProfile=false;
  void selectTab(int i) {
    if(i==2){ask();return;}
    if(i==activeTab)return;
    _navigationGeneration++;
    _feedSearchFocus.unfocus();
    setState((){
      activeTab=i;

      if(i==4)visitedProfile=true;
      if(i==0||i==1){
        final nextMine=i==1;
        if(mineOnly!=nextMine){mineOnly=nextMine;_resetFeedSearch();category='All';feedCursors.clear(); window=15;}
      }
    });
    widget.onTabChanged?.call(i);
  }
  void profile()=>selectTab(4);
  Future<void> profileAction(String action) async {
    if(action=='location'){await chooseArea();return;}
    if(action=='myPosts'){_showMyPosts();return;}
  }
  Widget _frame(Widget child) => _BrandFrame(user:widget.user, avatar:_homeAvatar,
      onProfile:profile,child:ColoredBox(color: _postBackground, child: child));
  final feedStorage=PageStorageBucket();
  Query<Map<String,dynamic>>? _lastFeedQuery;
  Stream<QuerySnapshot<Map<String,dynamic>>>? _lastFeedStream;
  Stream<QuerySnapshot<Map<String,dynamic>>> stableFeedStream(Area selected){
    final q=feedQuery(selected);
    if(_lastFeedQuery!=q||_lastFeedStream==null){_lastFeedQuery=q;final ready=serverReady;
      _lastFeedStream=q.snapshots(includeMetadataChanges:true).map((event){
        if(!event.metadata.isFromCache && ready!=null && !ready.isCompleted)ready.complete();
        return event;
      }).handleError((Object e){
        if(ready!=null && !ready.isCompleted)ready.complete();
        throw e;
      });}
    return _lastFeedStream!;
  }
  Widget questionCard(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> d) {
    if (blockedMembers.contains(d['uid'])) return const SizedBox.shrink();
    if (!mineOnly && d['planClosed'] == true) {
      if (!isActivity(d['category']) || d['uid'] == widget.user.uid) return const SizedBox.shrink();
      // Keep ended plans accessible to accepted participants, not new viewers.
      return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        key: ValueKey('ended:${ref.path}'),
        stream: ref.collection('activity_interest').doc(widget.user.uid).snapshots(),
        builder: (context, snapshot) => snapshot.data?.data()?['status'] == 'accepted'
            ? buildQuestionCard(ref, d) : const SizedBox.shrink(),
      );
    }
    return buildQuestionCard(ref, d, inMyPosts: mineOnly && activeTab == 1);
  }
  Widget buildQuestionCard(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> d,
      {bool inMyPosts = false, bool inSavedPosts = false}) {
    final status = d['status'] as String? ?? 'pending';
    final approved = status == 'approved';
    final author = d['author'] as String? ?? 'Member';
    
    void openAnswers() => Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AnswersPage(question: ref, user: widget.user)));
    final isOwner = d['uid'] == widget.user.uid;
    // Only the owner on My Posts gets the full stored area.
    final ownCard = inMyPosts && isOwner;
    final areaId = ref.parent.parent?.id;
    final VoidCallback? openMember = isOwner
        ? null
        : d['uid'] is String
        ? () => communityOpen(context, PublicMemberPage(
            user: widget.user, sourcePost: ref, uid: d['uid'] as String))
        : null;
    return Padding(
      padding: EdgeInsets.only(bottom: ownCard ? 0 : 12),
      child: LocalbyPostCard(
        stripe: ownCard ? categoryColor(d['category'] as String? ?? 'Local Help') : null,
        key: ValueKey(ref.path),
        onProfile: openMember,
        avatar: SyncedAvatar(radius:19.5,viewer: widget.user, uid: d['uid'], fallback: author),
        author: _withMedal(widget.user,d['uid'],SyncedAuthor(
          viewer: widget.user, uid: d['uid'], fallback: author,
          builder: (name) => InkWell(
            onTap:openMember, borderRadius:BorderRadius.circular(4),
            child:Padding(padding:const EdgeInsets.only(right:3),
              child:Text(name, maxLines:1, overflow:TextOverflow.ellipsis))))),
        collectionLayout: ownCard || inSavedPosts,
        city: ownCard || inSavedPosts ? '' : _postCity(areaId),
        postingLocation: ownCard ? myPostLocation(areaId)
            : inSavedPosts ? _postCity(areaId) : '',
        metadata: [
          replyTimeLabel(d['createdAt']),
          if (d['editedAt'] is Timestamp) 'Edited',
        ].join(' · '),
        menu: Row(mainAxisSize: MainAxisSize.min, children: [
            if (approved && !ownCard) _BookmarkButton(key:ValueKey(ref.path),uid:widget.user.uid,post:ref),
            if (!isOwner && d['uid'] is String) SizedBox.square(dimension: 42, child: PopupMenuButton<String>(icon: postOptionsIcon, padding: EdgeInsets.zero, onSelected:(action){if(action=='report')reportContent(context,widget.user,ref.path);if(action=='block')toggleBlock(context,widget.user,d['uid'] as String,false);},itemBuilder:(_)=>const [PopupMenuItem(value:'report',child:Text('Report post')),PopupMenuItem(value:'block',child:Text('Block member'))])),
            if (isOwner) SizedBox.square(dimension: 42, child: PopupMenuButton<String>(icon: postOptionsIcon, tooltip: 'Post options', padding: EdgeInsets.zero, enabled: !deletingQuestions.contains(ref.path),
              onSelected: (action) { if (action == 'edit') editQuestion(ref, d); if (action == 'delete') deleteQuestion(ref); },
              itemBuilder: (_) => [if (activePost(d)) const PopupMenuItem(value: 'edit', child: Text('Edit post')), const PopupMenuItem(value: 'delete', child: Text('Delete post'))])),

        ]),
        tags: postTags(d),
        body: postBody(d),
        actions: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          if (approved && isActivity(d['category'])) ActivityInterestButton(
            key: ValueKey('interest:${ref.path}'), question: ref, user: widget.user,
            owner: isOwner, blocked:Set.of(blockedMembers), closed: d['planClosed'] == true,
            likeButton: QuestionLikeButton(key: ValueKey('like:${ref.path}'), question: ref, user: widget.user, count: d['likeCount'] is int ? d['likeCount'] as int : 0),
          )
          else if (approved) Row(children: [QuestionLikeButton(key:ValueKey('like:${ref.path}'),question:ref,user:widget.user,count:d['likeCount'] is int?d['likeCount'] as int:0),
            const SizedBox(width: 4), _chatControl(openAnswers,DirectReplyCount(key: ValueKey('reply-count:${ref.path}:${widget.user.uid}'), question:ref,user:widget.user,isOwner:isOwner,blockedMembers:Set<String>.of(blockedMembers)))])
          else Padding(padding: const EdgeInsets.only(top: 5), child: Text(status == 'rejected' ? 'Post not approved' : 'Under Review', style: TextStyle(fontSize: 12, color: status == 'rejected' ? Colors.red.shade700 : Colors.orange.shade900, fontWeight: FontWeight.w600))),
        ]),
      ),
    );
  }

  Widget groupTile(String name, IconData icon, String description) {
    final active = category == name;
    final ink = active ? _goldInk : const Color(0xFF0F2942);
    final label = switch(name) {
      'All' => 'All Feed',
      'Local Help' => 'Local\nHelp',
      learnTeach => 'Learn &\nTeach',
      _ => name,
    };
    return Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),
      child:Semantics(selected:active,hint:description,button:true,
        child:Material(color:Colors.white,clipBehavior:Clip.antiAlias,
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12),
            side:BorderSide(color:active?_homeActionGold:const Color(0xffd7e1ed),width:active?1.8:1)),
          child:Ink(
            decoration: active ? const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFFDF5),
                  Color(0xFFFFF4CF),
                  Color(0xFFFFE696),
                  Color(0xFFFFCF52),
                ],
                stops: [0.0, 0.38, 0.72, 1.0],
              ),
            ) : null,
            child:InkWell(onTap:()=>changeCategory(name),child:Padding(
            padding:const EdgeInsets.symmetric(vertical:6,horizontal:2),
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              Icon(icon,color:ink,size:23),
              const SizedBox(height:4),
              SizedBox(height:MediaQuery.textScalerOf(context).scale(13)*2.5,
                child:Center(child:FittedBox(fit:BoxFit.scaleDown,
                  child:Text(label,textAlign:TextAlign.center,maxLines:2,softWrap:false,
                    style:feedFilterLabelStyle.copyWith(color: active ? _goldInk : const Color(0xFF101114)))))),
            ]))))))));
  }
  Widget exploreAreas() => Padding(
    padding: const EdgeInsets.only(top: 0),
    child: ExploreAreaStrip(
      selected: allAreas ? 2 : nearbySelected ? 1 : 0,
      cityOnly: browseArea?.name.isEmpty == true,
      onSelect: _filterPosts,
    ),
  );

  Future<void> _welcomeGps() async {
    if (loadingArea || locating || area != null) return;
    setState(() => locating = true);
    try {
      final selected = await _browseGps();
      if (mounted && area == null) await saveArea(selected);
    } catch (e) {
      if (mounted) message(context, errorText(e));
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> _manualWelcomeArea() async {
    if (loadingArea || locating || area != null) return;
    setState(() => locating = true);
    try {
      final picked = await showDialog<Area>(
        context: context,
        builder: (_) => const AreaDialog(),
      );
      if (mounted && picked != null && area == null) {
        await saveArea(picked);
      }
    } catch (e) {
      if (mounted) message(context, errorText(e));
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Widget _welcomeFeed() => Column(
    key: const ValueKey('first-location-feed'),
    children: [
      feedHeader(null),
      if (locating) const LinearProgressIndicator(minHeight: 2),
      if (!loadingArea) Expanded(
        child: LocalbyWelcomeScreen(
          onUpdate: locating ? null : _welcomeGps,
          onManual: locating ? null : _manualWelcomeArea,
        ),
      ),
    ],
  );

  Widget _categoryRow() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [groupTile('All', Icons.apps, 'Explore all'), groupTile('Local Help', Icons.volunteer_activism_outlined, 'Ask for help'), groupTile('Services', Icons.handyman_outlined, 'Find services'), groupTile(letsGo, Icons.groups_outlined, 'Find a buddy'), groupTile(learnTeach, Icons.school_outlined, 'Learn or teach')]);

  Widget feedHeader(Area? selected, {String? countLabel}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (!mineOnly) ColoredBox(
      color: selected == null ? const Color(0xFFF8F7F3) : const Color(0xFFFFFCF4),
      child: Container(
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.zero,
      decoration: const BoxDecoration(gradient: LinearGradient(
        colors: [Color(0xFF06182D), Color(0xFF092740), Color(0xFF0C324A)],
        begin: Alignment.topCenter, end: Alignment.bottomCenter),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CustomPaint(
          painter: const _FeedDividerGlow(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(_homeLabelLeft,0,14,0), child: Column(children: [
            if (selected == null) ...[
              const SizedBox(height: 12),
              Material(color: const Color(0x33FFFFFF),
                shape: const StadiumBorder(side: BorderSide(color: Color(0x55FFFFFF))),
                child: InkWell(onTap: loadingArea || locating ? null : chooseArea,
                  customBorder: const StadiumBorder(),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(children: [
                      const Icon(Icons.location_on_outlined, color: gold),
                      const SizedBox(width: 8),
                      Expanded(child: Text(loadingArea ? 'Loading location…' : 'Location not set',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15))),
                      const Icon(Icons.chevron_right, color: Colors.white),
                    ])))),
            ] else ...[
              const SizedBox(height: 10),
              FeedLocationRow(
                radiusKm: _feedRadiusKm,
                address: locating ? 'Detecting location…' : allAreas ? _cityTitle(browsing(selected).city) : browsing(selected).label,
                onChange: locating || loadingArea ? null : () => exploreLocation(selected),
              ),
            ],
            ])),
            if (selected != null) exploreAreas() else const SizedBox(height:16),
          ]),
        ),
      ]),
    )),
    if (loadingArea || locating) const LinearProgressIndicator(minHeight: 2),

    if (selected != null && !mineOnly) ...[
      Container(
        decoration: const BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFCF4), Color(0xFFFFF7E1),
            Color(0xFFFFEEC0), Color(0xFFFFE6A0),
          ],
          stops: [0, .35, .72, 1],
        )),
        padding: const EdgeInsets.fromLTRB(_categoryInset, 12, 9, 15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(left: _homeLabelLeft - _categoryInset, bottom: 6),
            child: _alignedHomeLabel('Select Category', color: brand, weight: FontWeight.w600),
          ),
          _categoryRow(),
        ]),
      ),
      Container(height: 1, decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [
          Color(0x00BEA573), Color(0xFFBEA573), Color(0x00BEA573),
        ]),
      )),
    ],
    if (selected != null) Padding(
      padding: mineOnly ? _postTitleInsets : const EdgeInsets.symmetric(horizontal: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(mineOnly ? 'My Posts'
          : areaHeading(browsing(selected), citywide: allAreas, nearby: nearbySelected),
          style: _postListHeading)),
        if(mineOnly && countLabel!=null) Text(countLabel,style:PostTypeStyle.meta),
        if (_canSearchFeed) ...[
          const SizedBox(width: 4),
          IconButton(
            tooltip: _feedSearchOpen ? 'Close search' : 'Search posts by keyword',
            onPressed: _toggleFeedSearch,
            icon: Icon(_feedSearchOpen ? Icons.close_rounded : Icons.search_rounded, color: brand, size: 24),
          ),
        ],
      ]),
      
      if(category==learnTeach && !mineOnly) Container(
 padding:const EdgeInsets.all(4),constraints:const BoxConstraints(minHeight:46),decoration:BoxDecoration(color:const Color(0xffe8eef5),borderRadius:BorderRadius.circular(15)),
 child:IntrinsicHeight(child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[for(final role in const ['All Posts','Learners','Tutors'])Expanded(child:Semantics(button:true,selected:lessonFilter==role,child:Material(color:lessonFilter==role?brand:Colors.transparent,borderRadius:BorderRadius.circular(12),child:InkWell(borderRadius:BorderRadius.circular(12),onTap:()=>setState((){lessonFilter=role;feedCursors.clear();window=15;}),child:Center(child:Text(role,textAlign:TextAlign.center,style:TextStyle(color:lessonFilter==role?Colors.white:brand,fontSize:14,fontWeight:FontWeight.w700)))))))]))),
 if (_canSearchFeed && _feedSearchOpen) _keywordSearchField(),
    ])),
  ]);
  Widget feedList(Area selected) {
    if (!mineOnly) {
      final target = browsing(selected);
      return ColoredBox(color: _postBackground, child: NearbyAreaFeed(
        key: ValueKey('$_areaRevision:${target.key}:$nearbySelected:$allAreas:$category:${target.point?.latitude}:${target.point?.longitude}'),
        alertUid:browseArea==null&&!allAreas&&!nearbySelected?widget.user.uid:null, target: target, radius: _feedRadiusKm, citywide: allAreas, center: target.point,
        category: category, header: feedHeader(selected), card: questionCard, onConfirmLocation: () => exploreLocation(selected),
        onExpandArea: allAreas ? null : () => _filterPosts(nearbySelected ? 2 : 1),
        lessonFilter:narrow?lessonFilter:'All Posts', keyword: _feedKeyword, blockedMembers: Set<String>.of(blockedMembers),
      ));
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    key: ValueKey('${selected.key}:$mineOnly:$allAreas:${browseArea?.key}:$category:${feedCursors.length}'),
    stream: stableFeedStream(selected), builder: (context, snapshot) {
      final rawDocs = snapshot.data?.docs ?? [];
      final visibleDocs = mineOnly ? rawDocs.where((d) => !endedPlanExpired(d.data(), DateTime.now())).toList() : rawDocs;
      final keyword = _feedKeyword;
      final docs = visibleDocs.where((d) =>
        !blockedMembers.contains(d.data()['uid']) && (!narrow||lessonRole(d.data())==lessonFilter) && matchesPostKeyword(d.data(), keyword)).toList();
      final showPages = !snapshot.hasError && snapshot.hasData && (feedCursors.isNotEmpty || rawDocs.length == pageSize);
      void more()=>setState((){window=math.min(50,window+15);});
      return RefreshIndicator(onRefresh:refreshPosts,child:NotificationListener<ScrollNotification>(
        onNotification:(n){if(_nextWindow(n)&&pageSize<50&&rawDocs.length==pageSize)more();return false;},
        child:CustomScrollView(physics:const AlwaysScrollableScrollPhysics(),key:PageStorageKey('feed:$mineOnly:$allAreas:${browseArea?.key}:$category'),slivers: [
        SliverPadding(padding: _postTitleGap, sliver: SliverToBoxAdapter(child: feedHeader(selected, countLabel: !snapshot.hasData ? null :
          feedCursors.isNotEmpty ? 'Page ${feedCursors.length + 1}' :
          "${docs.length}${showPages ? '+' : ''} ${docs.length == 1 && !showPages ? 'post' : 'posts'}"))),
        if(mineOnly) const SliverToBoxAdapter(child:Divider(height:1,color:Color(0xffffc329))),
        if (snapshot.hasError) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(snapshot.error!), textAlign: TextAlign.center)))
        else if (!snapshot.hasData) const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())))
        else if (docs.isEmpty && keyword.isNotEmpty) const SliverToBoxAdapter(child: Padding(
          padding: EdgeInsets.all(24), child: Text('No matching posts on this page. Try another keyword or check the next page.', textAlign: TextAlign.center)))
        else if (docs.isEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20,24,20,30),child: Column(children:[
          Container(width:76,height:76,decoration:const BoxDecoration(color:Color(0xFFE8EEF5),shape:BoxShape.circle),child:const Icon(Icons.forum_outlined,color:brand,size:34)),
          const SizedBox(height:14),Text(mineOnly?'No posts yet':category!='All'?'No matching posts':'No posts here yet',style:const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
          const SizedBox(height:6),const Text('Start a conversation or explore another area.',textAlign:TextAlign.center,style:TextStyle(color:Colors.black54)),
        ])))
        else SliverPadding(padding: mineOnly ? EdgeInsets.zero : _postListInsets, sliver: SliverList(delegate: SliverChildBuilderDelegate((context, i) => questionCard(docs[i].reference, docs[i].data()), childCount: docs.length))),
        if(showPages && pageSize<50 && rawDocs.length==pageSize)
          SliverToBoxAdapter(child:TextButton(onPressed:more,child:const Text('Load more')))
        else if (showPages) SliverToBoxAdapter(child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [TextButton(onPressed: feedCursors.isEmpty ? null : () => setState(() => feedCursors.removeLast()), child: const Text('Previous')), Text('Page ${feedCursors.length + 1}'), TextButton(onPressed: rawDocs.length < 50 ? null : () => setState(() => feedCursors.add(rawDocs.last)), child: const Text('Next'))])),
        const SliverToBoxAdapter(child: SizedBox(height: 84)),
      ])));
    });
  }
  @override
  Widget build(BuildContext context) {
    final selected = area;
    return Scaffold(
      bottomNavigationBar: widget.onTabChanged == null && !_localbyKeyboardOpen(context)
          ? LocalbyBottomNavigation(selectedIndex:activeTab,onSelected:selectTab,noticeUid:widget.user.uid) : null,
      body: _frame(IndexedStack(index:activeTab==3?1:activeTab==4?2:0,children:[
        PageStorage(bucket:feedStorage,child: selected == null && !mineOnly
            ? _welcomeFeed() : feedList(selected ?? const Area('', ''))),
        if(activeTab==3) SafeArea(child:_SavedFeed(uid:widget.user.uid, blocked:blockedMembers,
          card:(ref, data) => buildQuestionCard(ref, data, inSavedPosts: true))) else const SizedBox.shrink(),
        if(visitedProfile) ProfilePage(user:widget.user,area:area,onAction:profileAction) else const SizedBox.shrink(),
      ])),
    );
  }
}

class AreaDialog extends StatefulWidget {
  const AreaDialog({super.key, this.initial, this.hint, this.forPost = false});
  final bool forPost;
  final String? hint;
  final Area? initial;
  @override
  State<AreaDialog> createState() => _AreaDialogState();
}
class _AreaDialogState extends State<AreaDialog> {
  late final TextEditingController city = TextEditingController(text: widget.initial?.city ?? '');
  late final TextEditingController area = TextEditingController(text: widget.initial?.name ?? '');
  final form = GlobalKey<FormState>();
  @override
  void dispose() { city.dispose(); area.dispose(); super.dispose(); }
  String? validate(String? value) => safeNeighborhood(clean(value ?? '')) ? null : 'Enter a neighborhood or city, not an exact address.';
  @override
  Widget build(BuildContext context) => AlertDialog(title: const Text('Confirm your area'), content: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
    if (widget.hint != null) ...[Text(widget.hint!), const SizedBox(height: 10)],
    const Text('Enter your city and neighborhood, colony, village or sector. Do not enter a house number or exact address.'),
    const SizedBox(height: 14), TextFormField(controller: city, maxLength: 60, validator: validate, style: widget.forPost ? _postChoiceStyle : null, decoration: InputDecoration(labelStyle: widget.forPost ? _postChoiceStyle : null, labelText: 'City')),
    const SizedBox(height: 8), TextFormField(controller: area, maxLength: 60, validator: validate, style: widget.forPost ? _postChoiceStyle : null, decoration: InputDecoration(labelStyle: widget.forPost ? _postChoiceStyle : null, labelText: 'Neighborhood / colony / sector')),
  ]))), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
    FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(context, Area(clean(city.text), clean(area.text))); }, child: const Text('Save'))]);
}

Future<bool?> showActivePostLimit(BuildContext context) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    barrierColor: Colors.black54,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    builder: (sheet) => SafeArea(top: false, child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 42, height: 4, decoration: BoxDecoration(
          color: const Color(0xFFD1D5DB), borderRadius: BorderRadius.circular(4))),
        const SizedBox(height: 22),
        const CircleAvatar(radius: 40, backgroundColor: Color(0xFFFFF2D2),
          child: Icon(Icons.file_copy_outlined, size: 40, color: Color(0xFFD38C00))),
        const SizedBox(height: 16),
        const Text('Active post limit reached', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 23, color: brand, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        const Text('You have 5 active posts. Delete one to create a new post.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.4, color: Color(0xFF394455))),
        const SizedBox(height: 22),
        SizedBox(width: double.infinity, child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white,
            minimumSize: const Size(0, 54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: () => Navigator.of(sheet).pop(true),
          child: const Text('Go to My Posts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)))),
        const SizedBox(height: 6),
        TextButton(onPressed: () => Navigator.of(sheet).pop(false),
          child: const Text('Cancel', style: TextStyle(color: brand, fontSize: 16, fontWeight: FontWeight.w600))),
      ]),
    )),
  );
}

class AskPage extends StatefulWidget {
  const AskPage({super.key, required this.area, required this.user, this.avatar = 0, this.onTab, this.initialCategory = '', this.initialChoice='',this.initialCustom=''});
  final int avatar;
  final ValueChanged<int>? onTab;
  final String initialCategory,initialChoice,initialCustom;
  final Area? area;
  final User user;
  @override
  State<AskPage> createState() => _AskPageState();
}
class _AskPageState extends State<AskPage> {
  // A draft never stores coordinates. Confirm a fresh posting area on resume.

  final question = TextEditingController();
  Area? _postingArea;
  bool _leaving=false;
  String? _saved;
  bool _resumed=false;
  String get _draftKey=>'localby.post.draft.v1.${widget.user.uid}';
  @override void initState(){
    super.initState();
    editorFocus.addListener(_editorChanged);
    _readDraft();
  }
  Future<void> _readDraft() async{
    try{
      final value=(await SharedPreferences.getInstance()).getString(_draftKey);
      if(mounted && value!=null && !_leaving && !busy)setState(()=>_saved=value);
    }catch(_){/* The form remains usable when device storage is unavailable. */}
  }
  void _resume(){
    try{
      final draft=jsonDecode(_saved!) as Map<String,dynamic>;
      final type=draft['category'] as String;
      final topic=draft['topic'] as String;
      final intent=draft['intent'] as String;
      final detail=draft['custom'] as String;
      final body=draft['text'] as String;
      setState((){
        category=postTypes.contains(type)?type:'';
        choice=guidedCategory(category)&&categoryChoices(category).any((c)=>c.$1==topic)?topic:'';
        learningIntent=const ['I want to Learn','I want to Teach'].contains(intent)?intent:'';
        custom=detail;
        question.text=body;
        _postingArea=null;
        _resumed=true;
      });
      message(context,'Confirm your posting area to continue.');
    }catch(_){message(context,'Could not open this draft.');}
  }
  Future<void> _leave([int? tab])async{
    if(busy||_leaving)return;
    _leaving=true;
    FocusScope.of(context).unfocus();
    try{
      if(question.text.trim().isNotEmpty||custom.trim().isNotEmpty||_resumed){
        final result=await showDialog<String>(context:context,barrierColor:const Color(0x78031526),builder:(ctx)=>Dialog(
          backgroundColor:Colors.white,insetPadding:const EdgeInsets.symmetric(horizontal:26),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),
          child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(20,24,20,12),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          const Center(child:CircleAvatar(radius:26,backgroundColor:Color(0xffffefc4),child:Icon(Icons.edit_note_rounded,size:32,color:brand))),
          const SizedBox(height:14),
          const Text('Discard your post?',textAlign:TextAlign.center,style:TextStyle(fontSize:22,fontWeight:FontWeight.w800,color:brand)),
          const SizedBox(height:5),
          Text(_saved!=null&&!_resumed?'Saving will replace your previous draft.':'You have unsaved changes.',textAlign:TextAlign.center,style:const TextStyle(fontSize:15,color:_homeSecondary)),
          const SizedBox(height:21),
          FilledButton.icon(onPressed:()=>Navigator.pop(ctx,'save'),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:brand,minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),icon:const Icon(Icons.save_outlined,size:20),label:const Text('Save as draft',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))),
          const SizedBox(height:10),
          OutlinedButton(onPressed:()=>Navigator.pop(ctx),style:OutlinedButton.styleFrom(foregroundColor:brand,side:const BorderSide(color:Color(0xff9cacc0)),minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),child:const Text('Keep writing',style:TextStyle(fontSize:16,fontWeight:FontWeight.w700))),
          TextButton(onPressed:()=>Navigator.pop(ctx,'discard'),child:const Text('Discard',style:TextStyle(color:Color(0xffb52e30),fontSize:15,fontWeight:FontWeight.w600)))
        ]))));
        if(!mounted||result==null)return;
        if(result=='save'||_resumed){
          final prefs=await SharedPreferences.getInstance();
          if(!mounted)return;
          final ok=result=='save'?await prefs.setString(_draftKey,jsonEncode({'text':question.text,'category':category,'topic':choice,'custom':custom,'intent':learningIntent})):await prefs.remove(_draftKey);
          if(!ok)throw StateError('Draft unavailable');
        }
      }
      if(!mounted||ModalRoute.of(context)?.isCurrent!=true)return;
      final callback=widget.onTab;
      Navigator.pop(context);
      if(tab!=null)callback?.call(tab);
    }catch(_){if(mounted)message(context,'Could not update your draft. Your text is still here.');}
    finally{_leaving=false;}
  }

  final editorFocus = FocusNode();
  void _editorChanged() {
    if (mounted) setState(() {});
  }
  DateTime confirmedAt = DateTime.now();
  late String category = postTypes.contains(widget.initialCategory) ? widget.initialCategory : isActivity(widget.initialCategory) ? letsGo : '';
  String learningIntent = '';
  late String choice=widget.initialChoice;
  late String custom=widget.initialCustom;
  bool get choiceReady=>postTypes.contains(category)&&(category!=learnTeach||learningIntent.isNotEmpty) && (!guidedCategory(category)||(categoryChoices(category).any((c)=>c.$1==choice)&&(choice!='Other'||custom.trim().isNotEmpty&&custom.length<=30&&!containsAbuse(custom))));

  bool busy = false;
  @override
  void dispose() { editorFocus.removeListener(_editorChanged); editorFocus.dispose(); question.dispose(); super.dispose(); }
  Future<void> publish() async {
    final confirmedArea = _postingArea;
    if (confirmedArea == null || busy || _leaving || !choiceReady) return;
    var stage = 'prepare';
    final raw = question.text.trim();
    if (!canSubmitPost(confirmedArea, raw, category == learnTeach ? 480 : 500)) return;
    final text = category == learnTeach ? '$learningIntent: $raw' : raw;
    if (containsAbuse(text)) { message(context, 'Please use respectful language.'); return; }
    if (text.length > 500) { message(context, 'Write a post between 5 and 500 characters.'); return; }
    setState(() => busy = true);
    try {
      if (DateTime.now().difference(confirmedAt) > const Duration(minutes: 5)) {
        final ok = await showDialog<bool>(context: context, builder: (dialog) =>
          AlertDialog(title: const Text('Confirm posting area'), content: Text(confirmedArea.label),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Back')),
              FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Confirm')),
            ]));
        if (!mounted || ok != true) return;
        confirmedAt = DateTime.now();
      }
      if(guidedCategory(category)&&!await categorySafetyCheck(context,category))return;
      if(!mounted || ModalRoute.of(context)?.isCurrent != true)return;
      stage = 'auth';
      final claims = await widget.user.getIdTokenResult(true);
      if (!mounted) return;
      if (claims.claims?['email_verified'] != true ||
          FirebaseAuth.instance.currentUser?.uid != widget.user.uid) {
        message(context, 'Verify your email and sign in again to post.');
        return;
      }
      final db = FirebaseFirestore.instance;
      stage = 'setup';
      const server = GetOptions(source: Source.server);
      final ready = await db.doc('localby_slot_setup/ready').get(server)
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (!ready.exists) {
        message(context, 'Posting setup is incomplete (POST-SETUP). Your text is still here.');
        return;
      }
      stage = 'profile';
      final author = await currentAuthor(widget.user);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      stage = 'count';
      final active = await _activeOwnedPosts(widget.user.uid).timeout(const Duration(seconds:15));
      if (active.length >= 5) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        final manage = await showActivePostLimit(context);
        if (mounted && manage == true && ModalRoute.of(context)?.isCurrent == true) {
          // false opens My Posts without announcing a successful submission.
          Navigator.pop(context, false);
        }
        return;
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final checkedTopic = choice == 'Other' ? custom.trim() : '';
      await _checkLocalbyText(checkedTopic.isEmpty ? text : '$checkedTopic\n$text');
      if (!mounted || (choice == 'Other' ? custom.trim() : '') != checkedTopic) return;
      final post = questionsFor(confirmedArea).doc();
      // The deployed slot-enforcing rules require an atomic reservation.
      final used = active.map((doc) => doc.data()['postSlot']).toSet();
      // Existing catalog records are immutable for ordinary users.
      stage = 'area';
      final catalog = db.collection('localby_area_catalog').doc(confirmedArea.key);
      final record = await catalog.get(server).timeout(const Duration(seconds: 15));
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (record.exists) {
        final city = record.data()?['city'], area = record.data()?['area'];
        if (city is! String || area is! String ||
            locationKey(city, area) != confirmedArea.key) {
          message(context, 'Please confirm your posting area again (POST-AREA).');
          return;
        }
      }
      stage = 'commit-slots';
      final candidates=const ['0','1','2','3','4'].where((id)=>!used.contains(id));
      bool committed=false;
      for(final slot in candidates){
        final batch=db.batch();
        batch.set(db.collection('localby_post_locations').doc(widget.user.uid), {'areaKey':confirmedArea.key,'confirmedAt':FieldValue.serverTimestamp()});
        if(!record.exists)batch.set(catalog,{'city':cityKey(confirmedArea.city),'area':areaKey(confirmedArea.name)});
        batch.set(db.collection('localby_slots').doc(widget.user.uid).collection('slots').doc(slot),{'area':confirmedArea.key,'id':post.id});
      batch.set(post,{...postLocationFields(confirmedArea.point),'postSlot': slot,'uid':widget.user.uid,'author':author,'text':text,'createdAt':FieldValue.serverTimestamp(),'status':'pending','category':category,'answerPrivacy':'private',if(guidedCategory(category)) ...{'topic':choice,'customTopic':choice=='Other'?custom.trim():'','safetyAccepted':true,'safetyAcceptedAt':FieldValue.serverTimestamp()},if(isActivity(category))'adultDeclared':true});
        try{await batch.commit();committed=true;break;}
        on FirebaseException catch(e){if(e.code!='permission-denied')rethrow;}
      }
      if(!committed)throw FirebaseException(plugin:'cloud_firestore',code:'permission-denied');
      if(_resumed && mounted){
        try{final key=_draftKey;await (await SharedPreferences.getInstance()).remove(key);}catch(_){debugPrint('Draft cleanup failed');}
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (e) {
      if (e is _SafetyError) {
        if (mounted) message(context, e.message);
        return;
      }
      final reason = e is FirebaseException ? e.code : e.runtimeType.toString();
      debugPrint('Localby publish [$stage] $reason');
      if (mounted) {
        message(context, reason == 'permission-denied'
          ? (stage == 'commit-slots'
              ? 'Post not sent. Check My Posts and retry (POST-SLOT).'
              : 'Unable to check posting permissions (POST-${stage.toUpperCase()}-DENIED). Your text is still here.')
          : errorText(e));
      }
    }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> _changePostingArea() async {
    if (busy || _leaving) return;
    FocusScope.of(context).unfocus();
    final value = await showModalBottomSheet<Area>(
      context: context, useSafeArea: true, isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => PostingAreaSheet(current: _postingArea, hint: widget.area));
    if (!mounted || value == null) return;
    setState(() { _postingArea = value; confirmedAt = DateTime.now(); });
  }

  Widget _postSelections() => Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Row(children:[
      IconButton(tooltip:'Back',padding:EdgeInsets.zero,alignment:Alignment.centerLeft,onPressed:busy?null:()=>_leave(),icon:const Icon(Icons.arrow_back_rounded,color:brand,size:25)),
      const Expanded(child:Text('Create your post',style:TextStyle(fontFamily: PostTypeStyle.family, color:brand,fontWeight:FontWeight.w700,fontSize:21))),
    ]),
    if(_saved!=null&&!_resumed)ValueListenableBuilder<TextEditingValue>(valueListenable:question,builder:(_,v,child)=>v.text.isEmpty&&custom.isEmpty?TextButton.icon(onPressed:busy?null:_resume,icon:const Icon(Icons.edit_note),label:const Text('Resume saved draft')):const SizedBox.shrink()),
    const Padding(padding:EdgeInsets.only(left:48,bottom:12),child:Align(
      alignment:Alignment.centerLeft,child:SizedBox(width:44,height:3,child:ColoredBox(color:_homeActionGold)))),
    OutlinedButton(
      onPressed: busy ? null : _changePostingArea,
      style: OutlinedButton.styleFrom(
        foregroundColor: _postingArea == null ? _goldInk : brand,
        minimumSize: Size(0, _postChoiceHeight(context)),
        padding: _postChoicePadding,
        visualDensity: VisualDensity.standard,
        backgroundColor: _postFill(_postingArea != null),
        side: _postBorder(_postingArea != null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(children: [
        Expanded(child: _PostChoiceLabel(
          Icons.location_on_outlined,
          _postingArea?.label ?? 'Select location',
          selected: _postingArea != null,
        )),
        _PostIndicator(selected: _postingArea != null),
      ]),
    ),
    const SizedBox(height:12),
    _PostDropdown(value:category,hint:'Select category',items:postTypes,
      icon:category.isEmpty?Icons.grid_view_rounded:categoryIcon(category),
      onChange:busy?null:(value){
        if(category==value)return;
        setState((){category=value;choice='';custom='';learningIntent='';});
      }),
    if(guidedCategory(category)) ...[
      const SizedBox(height:10),
      _PostDropdown(value:choice,hint:category==letsGo?'Choose activity':category==learnTeach?'Choose subject':'Choose service',
        items:categoryChoices(category).map((e)=>e.$1).toList(),
        icon:Icons.label_outline,onChange:busy?null:(v)=>setState((){choice=v;custom='';learningIntent='';})),
      if(choice=='Other') TextFormField(key:ValueKey(category),initialValue:custom,enabled:!busy,
        maxLength:30,style:_postChoiceStyle,
        decoration:const InputDecoration(labelText:'Specify topic',labelStyle:_postChoiceStyle),
        onChanged:(v)=>setState(()=>custom=v)),
    ],
    if(category==learnTeach)...[
      const SizedBox(height:10),
      _PostDropdown(value:learningIntent,hint:'I want to',items:const ['I want to Learn','I want to Teach'],
        icon:Icons.school_outlined,onChange:busy?null:(v)=>setState(()=>learningIntent=v)),
    ],
  ]);

  Widget _editor(int limit, {bool fill = false}) => PostEditor(
    fill:fill, selectionsReady:choiceReady,area:_postingArea,category:category,
    controller:question,focus:editorFocus,limit:limit,busy:busy);

  Widget _footer(bool showArt, int limit) => Column(mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (showArt) Image.asset('assets/localby_post_street.png', height: 78, fit: BoxFit.contain, excludeFromSemantics: true),
      Container(margin:const EdgeInsets.symmetric(vertical:5),padding:const EdgeInsets.symmetric(vertical:6,horizontal:9),decoration:BoxDecoration(color:const Color(0xffeef6ff),borderRadius:BorderRadius.circular(12)),child:const Row(children: [
        Icon(Icons.verified_user_outlined, color: brand, size: 20),
        SizedBox(width: 7),
        Expanded(child: Text('Localby reviews all posts before approval.\nPosts that violate our guidelines are rejected.',
          style: TextStyle(fontFamily: PostTypeStyle.family, color: brand, fontSize: 11.5, height: 1.28))),
      ])),
      ValueListenableBuilder<TextEditingValue>(valueListenable: question, builder: (_, value, child) {
        final ready = !busy && choiceReady && canSubmitPost(_postingArea, value.text, limit);
        return FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: _homeActionGold,
            minimumSize:const Size(0,48),foregroundColor:_goldInk,textStyle:Theme.of(context).textTheme.labelLarge!.copyWith(fontFamily: PostTypeStyle.family, fontSize:15,fontWeight:FontWeight.w700),
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),
            disabledBackgroundColor: const Color(0xFFE3E8EE), disabledForegroundColor: _muted),
          icon: Icon(Icons.send_outlined, color: ready ? _goldInk : _muted, size: 19),
          onPressed: ready ? publish : null, label: Text(busy ? 'Submitting…' : 'Post to neighbors'));
      }),
    ]);

  @override
  Widget build(BuildContext context) {
    final keyboard = _localbyKeyboardOpen(context) || MediaQuery.viewInsetsOf(context).bottom > 0;
    final composing = keyboard && editorFocus.hasFocus;
    final limit = category == learnTeach ? 480 : 500;
    void go(int tab)=>_leave(tab);
    return PopScope(canPop:false,onPopInvokedWithResult:(didPop,result){if(!didPop)_leave();},child:Scaffold(backgroundColor:Colors.white,
      bottomNavigationBar: keyboard?null:LocalbyBottomNavigation(
        composing:true,selectedIndex:-1,onSelected:go),
      body:_BrandFrame(user:widget.user,avatar:widget.avatar,onProfile:()=>go(4),
        child:ColoredBox(color:Colors.white,child:Padding(padding:const EdgeInsets.fromLTRB(14,0,14,6),
          child:LayoutBuilder(builder:(_,bounds){
            // Collapse only while the post field owns focus, never the custom topic.
            final form = Column(children:[
              Offstage(offstage:composing,child:Padding(
                padding:const EdgeInsets.only(top:6),child:_postSelections())),
              if(composing) ConstrainedBox(constraints:const BoxConstraints(minHeight:42),child:Row(children:[
                Expanded(child:Text([_postingArea?.label??'',category,if(choice.isNotEmpty)choice].join(' · '),
                  style:_postChoiceStyle,maxLines:1,overflow:TextOverflow.ellipsis)),
                TextButton(onPressed:()=>editorFocus.unfocus(),child:const Text('Change',style:_postChoiceStyle)),
              ])),
            ]);
            return Column(children:[
              Expanded(child:CustomScrollView(
                keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.manual,
                slivers:[
                  SliverToBoxAdapter(child:form),
                  SliverFillRemaining(hasScrollBody:false,child:Padding(
                    padding:const EdgeInsets.only(bottom:12),child:ConstrainedBox(
                      constraints:BoxConstraints(minHeight:MediaQuery.textScalerOf(context).scale(14)>22?335:210),
                      child:_editor(limit,fill:true)))),
                ],
              )),
              ConstrainedBox(constraints:BoxConstraints(maxHeight:bounds.maxHeight * .48),
                child:SingleChildScrollView(primary:false,reverse:true,
                  child:_footer(!keyboard && bounds.maxHeight>=535,limit))),
            ]);
          }))))));
  }
}

// Edit the existing document, preserving its ID, author, creation time and replies.
class EditQuestionPage extends StatefulWidget {
  const EditQuestionPage({super.key, required this.question, required this.user, required this.initialData});
  final DocumentReference<Map<String, dynamic>> question;
  final User user;
  final Map<String, dynamic> initialData;
  @override
  State<EditQuestionPage> createState() => _EditQuestionPageState();
}

class _EditQuestionPageState extends State<EditQuestionPage> {
  late final TextEditingController question;
  late String category;
  late String role;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    role=lessonRole(widget.initialData);
    question=TextEditingController(text:postBody(widget.initialData));
    category = questionCategories.contains(widget.initialData['category'])
        ? widget.initialData['category'] as String : 'General';
  }
  @override
  void dispose() { question.dispose(); super.dispose(); }

  Future<void> save() async {
    if (busy) return;
    final raw=question.text.trim();
    if(raw.isEmpty){message(context,'Enter your post.');return;}
    final text=role.isEmpty?raw:"I want to ${role=='Learners'?'Learn':'Teach'}: $raw";
    if (containsAbuse(text)) { message(context, 'Please use respectful language.'); return; }
    final selectedCategory = category;
    if (text.length < 5 || text.length > 500) {
      message(context, 'Write a post between 5 and 500 characters.');
      return;
    }
    if (text == widget.initialData['text'] && selectedCategory == widget.initialData['category']) {
      message(context, 'Make a change before saving.');
      return;
    }
    setState(() => busy = true);
    try {
      await _checkLocalbyText(text);
      if (!mounted) return;
      if(guidedCategory(selectedCategory)&&!await categorySafetyCheck(context,selectedCategory))return;
      if(!mounted || ModalRoute.of(context)?.isCurrent != true)return;
      await FirebaseFirestore.instance.runTransaction<void>((transaction) async {
        final current = (await transaction.get(widget.question)).data();
        if (current == null || current['uid'] != widget.user.uid) {
          throw Exception('This question is no longer available for editing.');
        }
        if (current['text'] != widget.initialData['text'] ||
            current['category'] != widget.initialData['category'] ||
            current['editedAt'] != widget.initialData['editedAt']) {
          throw Exception('This question changed. Go back and open Edit question again.');
        }
        transaction.update(widget.question, {
          'text': text, 'category': selectedCategory,
          'status': 'pending', 'editedAt': FieldValue.serverTimestamp(),
        });
      });
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (e) { if (mounted) message(context, errorText(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit post')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Update your post', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: brand)),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(initialValue: category, isExpanded: true,
        style: _postChoiceStyle,
        decoration: const InputDecoration(labelText: 'Post type', labelStyle: _postChoiceStyle),
        items: [DropdownMenuItem(value: category, child: Text(category))],
        onChanged: null),
      const SizedBox(height: 16),
      if(role.isNotEmpty) DropdownButtonFormField<String>(initialValue:role, isExpanded:true, style:_postChoiceStyle,
        items:const [DropdownMenuItem(value:'Learners',child:Text('Looking for a Tutor')),
          DropdownMenuItem(value:'Tutors',child:Text('Offering Lessons'))],
        onChanged:busy?null:(value){if(value!=null)setState(()=>role=value);}),
      TextField(controller: question, enabled: !busy, maxLines: 6, maxLength: role.isEmpty?500:480,
        decoration: const InputDecoration(labelText: 'Your post', alignLabelWithHint: true)),
      const SizedBox(height: 12),
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('After editing, your post will be hidden from the public feed until the Localby Support Team approves it again. Existing replies are retained.'))),
      const SizedBox(height: 20),
      FilledButton.icon(onPressed: busy ? null : save, icon: const Icon(Icons.check),
        label: Text(busy ? 'Saving…' : 'Save & submit for approval')),
    ])),
  );
}

class AnswersPage extends StatefulWidget {
  const AnswersPage({super.key, required this.question, required this.user,this.focusAnswer,this.responderUid});
  final String? focusAnswer, responderUid;
  final DocumentReference<Map<String, dynamic>> question;
  final User user;
  @override
  State<AnswersPage> createState() => _AnswersPageState();
}
class _AnswersPageState extends State<AnswersPage> {
  final proof=ValueNotifier<String?>(null);
  String? warning;
  final answer = TextEditingController();
  final Set<String> blockedMembers = {};
  StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? blockSubscription;
  bool busy = false;
  @override void initState(){super.initState();blockSubscription=blocksFor(widget.user.uid).limit(100).snapshots().listen((s){if(mounted)setState((){blockedMembers..clear()..addAll(s.docs.map((d)=>d.id));});},onError:(Object e){if(mounted)message(context,errorText(e));});}
  @override
  void dispose() { proof.dispose();blockSubscription?.cancel();answer.dispose(); super.dispose(); }
  Future<void> _startChat(String text) async {
    final token=await widget.user.getIdToken(true).timeout(const Duration(seconds:12));
    if(token==null || FirebaseAuth.instance.currentUser?.uid!=widget.user.uid){
      throw const _SafetyError('Sign in again (CHAT-AUTH).');
    }
    final project=Firebase.app().options.projectId;
    final response=await http.post(
      Uri.https('us-central1-$project.cloudfunctions.net','/localbyStartChat'),
      headers:{'Authorization':'Bearer $token','Content-Type':'application/json'},
      body:jsonEncode({'data':{'areaId':widget.question.parent.parent!.id,
        'questionId':widget.question.id,'text':text}}),
    ).timeout(const Duration(seconds:45));
    if(response.statusCode==404)throw const _SafetyError('Chat service missing (CHAT-404).');
    dynamic body;
    try {body=jsonDecode(response.body);} on FormatException {
      throw _SafetyError('Chat service unavailable (CHAT-HTTP-${response.statusCode}).');
    }
    final result=body is Map ? body['result']??body['data'] : null;
    if(response.statusCode==200 && result is Map && result['answerId'] is String){
      if(result['existing']==true)throw const _SafetyError('Open the existing conversation (CHAT-EXISTS).');
      return;
    }
    final error=body is Map ? body['error'] : null;
    final reason=error is Map ? error['message'] : null;
    const messages={
      'CHAT-AUTH':'Verify your email and sign in again.',
      'CHAT-ACCESS':'This conversation is unavailable.',
      'CHAT-POST':'This post cannot receive private messages.',
      'CHAT-CLOSED':'This request is closed.',
      'CHAT-TEXT':'Please edit your message.',
      'CHAT-STORE':'Could not save the request. Please retry.',
    };
    if(reason is String && messages.containsKey(reason)){
      throw _SafetyError('${messages[reason]} ($reason)');
    }
    throw _SafetyError('Chat service unavailable (CHAT-HTTP-${response.statusCode}).');
  }
  Future<void> send() async {
    final text=answer.text.trim();
    if(text.isEmpty || text.length>500 || busy)return;
    setState(() {busy=true;warning=null;});
    try {
      await _checkLocalbyText(text);
      if(!mounted)return;
      await _startChat(text);
      if(mounted && answer.text.trim()==text)answer.clear();
    } on _SafetyError catch(e) {
      if(mounted)setState(()=>warning=e.message);
    } catch(e){if(mounted)setState(()=>warning=errorText(e));}
    finally { if (mounted) setState(() => busy = false); }
  }
  late final _postStream = widget.question.snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>>? _replyStream;
  String? _replyStreamKey;
  late final Future<DocumentSnapshot<Map<String,dynamic>>>? _focusedRoot = widget.focusAnswer == null ? null : widget.question.collection('answers').doc(widget.focusAnswer).get();
  Stream<QuerySnapshot<Map<String,dynamic>>> repliesFor(bool questionOwner, String? responder) {
    final uid = questionOwner ? responder : widget.user.uid;
    final key = '$questionOwner:$uid';
    if (_replyStreamKey != key || _replyStream == null) {
      Query<Map<String,dynamic>> query = widget.question.collection('answers');
      if (uid != null) query = query.where('uid', isEqualTo: uid);
      _replyStream = query.orderBy('createdAt', descending: true).limit(100).snapshots(includeMetadataChanges:true);
      _replyStreamKey = key;
    }
    return _replyStream!;
  }
  Widget postHeader(Map<String,dynamic> data, {required bool dedicated}) {
    return Container(
      width: double.infinity, color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal:16,vertical:12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(postBody(data), style: PostTypeStyle.body),
        if (dedicated && data['category'] == learnTeach) const TutorFeesNote(),
      ]),
    );
  }
  Widget conversationBody(Map<String,dynamic> data, bool questionOwner, String? responder) {
    if (responder != null && (responder == data['uid'] || blockedMembers.contains(responder))) {
      return const Center(child: Text('Conversation unavailable.'));
    }
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
      key: ValueKey('$questionOwner:$responder'), stream: repliesFor(questionOwner, responder),
      builder: (context, replies) {
        if (replies.hasError) return Center(child: Text(errorText(replies.error!)));
        if (!replies.hasData) return const Center(child: CircularProgressIndicator());
        final all = replies.data!.docs;
        final docs = all.where((d) => (questionOwner || d.data()['uid'] == widget.user.uid)
          && (responder == null || d.data()['uid'] == responder)
          && d.data()['uid'] is String && d.data()['uid'] != data['uid']
          && !blockedMembers.contains(d.data()['uid'])).toList();
        if (docs.isNotEmpty && (!questionOwner || responder != null)) {
          return DirectConversation(key: ValueKey('${widget.question.path}:${questionOwner ? responder : widget.user.uid}'),
            user: widget.user, roots: docs, peer:questionOwner?responder:data['uid'], proof:proof, questionOwner: questionOwner);
        }
        if (docs.isEmpty) {
          if (questionOwner || all.isNotEmpty) return const Center(child: Text('No replies available.'));
          return _threadLayout(
            const Center(child: Text('Start a conversation.')),
            _footerFrame([
              if(warning!=null) _warningCard(warning!,()=>setState(()=>warning=null))
              else const Padding(padding:EdgeInsets.all(8),child:Text('Send up to 2 messages before the post owner accepts.',style:_smallHint,textAlign:TextAlign.center)),
              ConversationComposer(controller: answer, busy: busy, onSend: send,
                onEdit:(){if(warning!=null)setState(()=>warning=null);}),
            ]),
          );
        }
        return OwnerReplyCards(user:widget.user,roots:docs);

      },
    );
  }
  Widget _replyPage(Map<String,dynamic> data, bool owner, String? responder) {
    final dedicated = !owner || responder != null;
    final peer = owner ? responder : data['uid'];
    final fallback = owner ? 'Conversation' : '${data['author'] ?? 'Member'}';
    return Scaffold(backgroundColor: _postBackground,
      appBar: AppBar(titleSpacing:0,actions:[if(dedicated&&peer is String&&peer!=widget.user.uid&&!blockedMembers.contains(peer))
      _SendThanks(key:ValueKey((widget.question.path,peer)),user:widget.user,post:widget.question,peer:peer,proof:proof)],title: dedicated ? MemberProfileLink(viewer:widget.user,uid:peer,enabled:!blockedMembers.contains(peer),sourcePost:owner?null:widget.question,child:Row(children: [
        SyncedAvatar(viewer: widget.user, uid: peer, fallback: fallback, radius: 17),
        const SizedBox(width: 9),
        Expanded(child: SyncedAuthor(viewer: widget.user, uid: peer, fallback: fallback,
          builder: (name) => _withMedal(widget.user,peer,Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)))),
      ])) : const Text('Replies')),
      body: Theme(data:Theme.of(context).copyWith(textTheme:Theme.of(context).textTheme.apply(fontFamily:_requestFont)),child:SafeArea(child: FixedReplyLayout(
        post: postHeader(data, dedicated: dedicated), preview: dedicated ? postBody(data) : null,
        conversation: conversationBody(data, owner, owner ? responder : widget.user.uid),
      ))));
  }
  Widget _statusPage(Widget body) => Scaffold(backgroundColor: canvas,
    appBar: AppBar(title: const Text('Replies')), body: SafeArea(child: body));
  @override Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
    stream: _postStream, builder: (context, snapshot) {
      if (snapshot.hasError) return _statusPage(Center(child: Text(errorText(snapshot.error!))));
      if (!snapshot.hasData) return _statusPage(const Center(child: CircularProgressIndicator()));
      final data = snapshot.data!.data();
      if (data == null || data['status'] != 'approved' || blockedMembers.contains(data['uid'])) {
        return _statusPage(const Center(child: Text('Post no longer available.')));
      }
      final owner = data['uid'] == widget.user.uid;
      if (isActivity(data['category'])) {
        return _statusPage(Center(child: ActivityInterestButton(
          question: widget.question, user: widget.user, owner: owner, closed: data['planClosed'] == true)));
      }
      if (!owner || widget.responderUid != null || widget.focusAnswer == null) {
        return _replyPage(data, owner, widget.responderUid);
      }
      // Notification deep links resolve the actual participant before opening the chat.
      return FutureBuilder<DocumentSnapshot<Map<String,dynamic>>>(future: _focusedRoot, builder: (context, focus) {
        if (focus.hasError) return _statusPage(Center(child: Text(errorText(focus.error!))));
        if (!focus.hasData) return _statusPage(const Center(child: CircularProgressIndicator()));
        final uid = focus.data!.data()?['uid'];
        if (uid is! String || uid == data['uid']) return _replyPage(data, true, null);
        return _replyPage(data, true, uid);
      });
    });
}

// V1.2: profile and appreciation. No Storage or paid backend required.
const avatarIcons = <IconData>[
  Icons.person_outline, Icons.face, Icons.face_2, Icons.face_3,
  Icons.face_4, Icons.face_5, Icons.sentiment_very_satisfied, Icons.psychology_outlined,
];
const avatarColors = <Color>[
  Color(0xFF234D70), Color(0xFF1976D2), Color(0xFF15805D), Color(0xFFB34A64),
  Color(0xFFA35B13), Color(0xFF006B78), Color(0xFF7749A8), Color(0xFF475569),
];
String titleName(String value) => clean(value).split(' ').map((s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}').join(' ');
int rewardPoints(int thanks) => thanks * 10;

DocumentReference<Map<String,dynamic>> profileRef(String uid) => FirebaseFirestore.instance.collection('localby_profiles').doc(uid);
Query<Map<String,dynamic>> ownContent(String collection, String uid) => FirebaseFirestore.instance.collectionGroup(collection).where('uid', isEqualTo: uid);
// Older closed plans may fill a page. Never infer free slots from page one alone.
typedef _OwnedPost = QueryDocumentSnapshot<Map<String,dynamic>>;
Query<Map<String,dynamic>> _ownedPage(String uid) =>
    ownContent('questions',uid).orderBy('createdAt',descending:true).limit(50);

Future<List<_OwnedPost>> _activeOwnedPosts(String uid, {QuerySnapshot<Map<String,dynamic>>? first}) async {
  const server = GetOptions(source:Source.server);
  final query = _ownedPage(uid);
  var page = first ?? await query.get(server);
  final active = <_OwnedPost>[];
  while (true) {
    for (final doc in page.docs) {
      if (activePost(doc.data())) active.add(doc);
      if (active.length == 5) return active;
    }
    if (page.docs.length < 50) return active;
    page = await query.startAfterDocument(page.docs.last).get(server);
  }
}

Future<String> currentAuthor(User user) async {
  final snap = await profileRef(user.uid).get();
  final name = snap.data()?['name'];
  return _usableDisplayName(name) ?? _usableDisplayName(authorName(user)) ?? 'Member';
}
const int illustratedAvatarCount = 70;
int avatarIndex(Object? value) => value is int && value >= 0 && (value < avatarIcons.length + illustratedAvatarCount || studioId(value)) ? value : 0;
String illustratedAvatarPath(int index) {
  final number = index - avatarIcons.length + 1;
  return 'assets/avatars/avatar_${number.toString().padLeft(2, '0')}.webp';
}
class LocalAvatar extends StatelessWidget {
  const LocalAvatar({super.key, required this.index, this.radius = 28});
  final int index;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final safeIndex = avatarIndex(index);
    if(studioId(safeIndex))return _Portrait(safeIndex,radius);
    if (safeIndex >= avatarIcons.length) {
      return CircleAvatar(radius: radius, backgroundColor: const Color(0xFFE8EFF6),
        child: ClipOval(child: Image.asset(illustratedAvatarPath(safeIndex),
          width: radius * 2, height: radius * 2, fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(Icons.person_outline, color: brand, size: radius * 1.15))));
    }
    return CircleAvatar(radius: radius, backgroundColor: avatarColors[safeIndex].withAlpha(35),
      child: Icon(avatarIcons[safeIndex], color: avatarColors[safeIndex], size: radius * 1.15));
  }
}
String _avatarFailure(FirebaseException e)=>switch(e.code){
 'unauthenticated'=>'Please sign in again to save your avatar.',
 'permission-denied'=>'Profile write denied. Check Firestore rules for ${Firebase.app().options.projectId}.',
 'unavailable'=>'Connect to the internet and retry saving your avatar.',
 _=>'Avatar not saved (${e.code}). Please retry.',
};

String avatarSavedMessage(bool shared)=>shared?'Avatar saved':'Avatar saved to your profile. Public sync pending.';

// Commit to the owner document independently of optional public records.
Future<bool> _saveAvatar(User user,int selected)async{
 if(avatarIndex(selected)!=selected)throw ArgumentError('Invalid avatar');
 final claims=await user.getIdTokenResult(true);
 if(claims.claims?['email_verified']!=true||FirebaseAuth.instance.currentUser?.uid!=user.uid){
   throw FirebaseException(plugin:'avatar',code:'unauthenticated');
 }
 final ref=profileRef(user.uid);
 final savedName=await FirebaseFirestore.instance.runTransaction<String>((tx)async{
   final profile=await tx.get(ref);
   final raw=profile.data()?['name'];
   final fallback=titleName(authorName(user)).trim();
   final name=raw is String&&raw.trim().isNotEmpty&&raw.length<=60?raw:
     fallback.isEmpty?'Member':fallback.substring(0,math.min(60,fallback.length));
   if(profile.exists){
     tx.update(ref,{'avatar':selected});
   }else{
     tx.set(ref,{'name':name,'bio':'','avatar':selected});
   }
   return name;
 });
 _rememberOwnDisplayName(user,savedName,avatar:selected);
 return _syncOwnDisplayName(user);
}

class _ProfileSkyline extends CustomPainter{
 @override bool shouldRepaint(_ProfileSkyline old)=>false;
 @override void paint(Canvas c,Size size){
 void box(double x,double y,double w,double h,int color)=>c.drawRect(Rect.fromLTWH(x,y,w,h),Paint()..color=Color(color));
 c.scale(size.width/412,1);
 for(int i=0;i<22;i++){
 double h=30+(i*37%49).toDouble();
 box(i*20.0,108-h,19,h,0x194eafdc);
 }
 for(int i=0;i<14;i++){
 final x=i*31.0-8;
 final y=[53.0,28.0,51.0,67.0,44.0,61.0,50.0][i%7];
 box(x,y,28,108-y,0xff164367);
 box(x+22,y,6,108-y,0xff123958);
 box(x+4,y-4,12,4,0xff164367);
 for(int a=0;a<3;a++){for(int j=0;y+j*10<94;j++){
 box(x+4+a*6,y+6+j*10,3,5,(i*7+a*11+j*3)%13==0?0xe6ffce68:0x554f92ae);
 }}
 }
 for(final x in [8.0,83.0,121.0,280.0,352.0,390.0]){
 final p=Paint()..color=const Color(0xff092e4d);
 c.drawCircle(Offset(x,84),10,p);c.drawCircle(Offset(x+10,87),9,p);
 box(x,87,3,16,0xff092e4d);
 }
 for(final x in [53.0,95.0,327.0,376.0]){
 c.drawCircle(Offset(x,10+x%15),1.4,Paint()..color=const Color(0xffffd578));
 }
 }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.user, required this.area,this.onAction});
  final User user;
  final Area? area;
  final ValueChanged<String>? onAction;
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}
class _ProfilePageState extends State<ProfilePage> {
  late final genderStream = genderDocument(widget.user.uid).snapshots();
  bool refreshingActivity = false;
  late final Stream<DocumentSnapshot<Map<String,dynamic>>> profileStream = profileRef(widget.user.uid).snapshots();
  @override void initState() { super.initState(); _reconnected.addListener(_retryActivity); }
  void _retryActivity() { if (mounted) unawaited(refresh()); }
  @override void dispose() { _reconnected.removeListener(_retryActivity); super.dispose(); }
  late Stream<int> activity = watchActivity();
  Stream<int> watchActivity() {
    final uid = widget.user.uid;
    return _ownedPage(uid).snapshots(includeMetadataChanges:true).asyncMap((page) async {
      if (page.metadata.isFromCache) return -1;
      return (await _activeOwnedPosts(uid,first:page)).length;
    });
  }
  bool signingOut = false;
  bool changingAvatar = false;
  Future<void> refresh() async {
    if (!mounted || refreshingActivity) return;
    refreshingActivity = true;
    try {
      setState(() => activity = watchActivity());
      await _syncOwnDisplayName(widget.user);
    } finally {
      refreshingActivity = false;
    }
  }
  Future<void> edit(Map<String,dynamic> data) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => EditLocalProfile(user: widget.user, data: data)));
  }
  // Save only the avatar and its public mirror, preserving the existing profile.
  Future<void> changeAvatar(int initial) async {
    if (changingAvatar || signingOut) return;
    setState(() => changingAvatar = true);
    try {
      final selected = await showModalBottomSheet<int>(context: context,
        isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => IllustratedAvatarPicker(initial: initial));
      if (!mounted || selected == null) return;
      final user = widget.user;
      final shared=await _saveAvatar(user,selected);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) message(context,avatarSavedMessage(shared));
    } on FirebaseException catch(e) {
      _pushLog('avatar save',e);
      if(mounted) message(context,_avatarFailure(e));
    } catch (e) {
      if (mounted) message(context, errorText(e));
    } finally {
      if (mounted) setState(() => changingAvatar = false);
    }
  }
  Future<void> logout() async {
    if (signingOut) return;
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Log out?'), content: const Text('Your online profile will be kept.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Log out'))]));
    if (!mounted || yes != true) return;
    setState(() => signingOut = true);
    try { await pushLogout(widget.user.uid); await FirebaseAuth.instance.signOut(); if (mounted && widget.onAction==null && Navigator.canPop(context)) Navigator.pop(context); }
    catch(e) { if (mounted) { message(context,errorText(e)); setState(() => signingOut = false); } }
  }
  Widget option(IconData icon, Color color, String label, String subtitle, VoidCallback tap) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: color==Colors.red?color.withAlpha(25):_lightGold, borderRadius: BorderRadius.circular(10)), child: Icon(icon,color:color==Colors.red?color:_goldInk,size:23)),
    title: Text(label,style: const TextStyle(fontFamily:PostTypeStyle.family,color:brand,fontWeight: FontWeight.w600,fontSize:15,height:1.35)), subtitle: Padding(padding:const EdgeInsets.only(top:3),child:Text(subtitle,style:const TextStyle(fontSize:13,height:1.38,color:_homeSecondary))), trailing: const Icon(Icons.chevron_right,size:20,color:Colors.black54), onTap: tap);
  Widget profileGroup(String title, List<Widget> items) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(4,0,4,7), child: Text(title,style:const TextStyle(fontFamily:PostTypeStyle.family,fontSize:17,height:1.35,fontWeight:FontWeight.w600,color:brand))),
      Card(color:Colors.white,elevation:0,margin:EdgeInsets.zero,clipBehavior:Clip.antiAlias,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20),side:const BorderSide(color:Color(0xffe1e9f2))),child:Column(children:[
        for(int i=0;i<items.length;i++) ...[if(i>0) const Divider(height:1,thickness:1,indent:64,endIndent:12,color:Color(0xFFEDF0F3)),items[i]],
      ])),
    ]));
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor:const Color(0xfff6f8fb),
    body: StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: profileStream, builder: (context,snap) {
      if (snap.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(snap.error!))));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final d = snap.data!.data() ?? <String,dynamic>{};
      final name = d['name'] as String? ?? titleName(authorName(widget.user));
      final bio = d['bio'] as String? ?? '';
      return RefreshIndicator(onRefresh: refresh, child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        Stack(alignment: Alignment.topCenter, children: [
          Container(height:106,decoration:const BoxDecoration(gradient:LinearGradient(colors:[brand,Color(0xff18517b),brand])),child:CustomPaint(painter:_ProfileSkyline(),size:const Size(double.infinity,106))),
          Padding(padding: const EdgeInsets.only(top: 17), child: Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(18,12,18,16), decoration: const BoxDecoration(color: Colors.white,borderRadius: BorderRadius.vertical(top: Radius.circular(30))), margin: const EdgeInsets.only(top: 75), child: Column(children: [
            const SizedBox(height: 38), StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: genderStream, builder:(context,genderSnap){
              final gender=genderSnap.data?.data()?['gender'];
              return Wrap(alignment:WrapAlignment.center,crossAxisAlignment:WrapCrossAlignment.center,spacing:7,children:[Text(name,textAlign:TextAlign.center,style:const TextStyle(color:brand,fontFamily:PostTypeStyle.family,fontSize:22,height:1.27,fontWeight:FontWeight.w700)),if(genderOptions.take(3).contains(gender))... [Row(mainAxisSize:MainAxisSize.min,children:[Icon(gender=='Male'?Icons.male_rounded:gender=='Female'?Icons.female_rounded:Icons.person_outline,size:19,color:const Color(0xff2869a6)),Text('$gender',style:const TextStyle(color:Color(0xff2869a6),fontSize:13,height:1.35,fontWeight:FontWeight.w500))])]]);
            }),
            const SizedBox(height:6),
 Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:4),decoration:BoxDecoration(color:widget.user.emailVerified?const Color(0xffe8f4ff):const Color(0xffffefcb),borderRadius:BorderRadius.circular(20)),child:Row(mainAxisSize:MainAxisSize.min,children:[Icon(widget.user.emailVerified?Icons.verified_rounded:Icons.warning_amber_rounded,size:16,color:widget.user.emailVerified?const Color(0xff2166a5):amberInk),const SizedBox(width:5),Text(widget.user.emailVerified?'Email verified':'Email not verified',style:const TextStyle(height:1.33,fontWeight:FontWeight.w500,fontSize:12,color:brand))])),
            const SizedBox(height: 8), Row(mainAxisAlignment: MainAxisAlignment.center,children: [const Icon(Icons.location_on_outlined,color: brand,size: 18), Flexible(child: Text(widget.area?.label ?? 'Area not selected',textAlign: TextAlign.center,style:const TextStyle(color:Color(0xff475569),fontWeight:FontWeight.w500,fontSize:13,height:1.38)))]),
            if ((d['profileCity'] as String? ?? '').isNotEmpty && cityKey(widget.area?.city??'')!=cityKey(d['profileCity'] as String)) ...[
              const SizedBox(height:5),
              Text("City · ${d['profileCity']}", textAlign:TextAlign.center, style:const TextStyle(color:brand)),
            ],
            if (bio.isNotEmpty) ...[const SizedBox(height: 5),Text(bio,textAlign: TextAlign.center,style:const TextStyle(color:_homeSecondary))],
            const SizedBox(height: 12), OutlinedButton.icon(style:OutlinedButton.styleFrom(backgroundColor:_lightGold,foregroundColor:_goldInk,side:const BorderSide(color:_borderGold),minimumSize:const Size(152,42)),onPressed: changingAvatar || signingOut ? null : () => edit(d), icon: const Icon(Icons.edit_outlined), label: const Text('Edit profile', style: TextStyle(fontFamily: PostTypeStyle.family, fontSize: 14, fontWeight: FontWeight.w600))),
          ]))),
          Positioned(
            top: 6, right: 6,
            child: IconButton(
              tooltip: 'Refresh activity',
              onPressed: refresh,
              padding: const EdgeInsets.all(7),
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              icon: Container(
                width: 34, height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x55030811),
                  border: Border.all(color: const Color(0x44FFFFFF)),
                ),
                child: const Icon(Icons.refresh, color: Colors.white, size: 21),
              ),
            ),
          ),
          Positioned(top: 20, child: Stack(clipBehavior: Clip.none, children: [CircleAvatar(radius:58,backgroundColor:Colors.white,child:CircleAvatar(radius:55,backgroundColor:gold,child:LocalAvatar(index:avatarIndex(d['avatar']),radius:53))), Positioned(right: 0,bottom: 0,child: Material(color: brand,shape: const CircleBorder(side:BorderSide(color:Colors.white,width:2)),child: IconButton(style:IconButton.styleFrom(tapTargetSize:MaterialTapTargetSize.shrinkWrap),constraints:const BoxConstraints.tightFor(width:36,height:36),padding:EdgeInsets.zero,tooltip: 'Change avatar',onPressed: changingAvatar || signingOut ? null : () => changeAvatar(avatarIndex(d['avatar'])),icon: const Icon(Icons.edit,color: Colors.white,size: 19))))])),
        ]),
        Padding(padding: const EdgeInsets.fromLTRB(16,14,16,20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,children: [
          StreamBuilder<int>(stream: activity, builder: (context, snap) {
            final data = snap.data;
            if (snap.hasError) {
              return ListTile(
                title: Text(errorText(snap.error!)),
                trailing: TextButton(onPressed: refresh, child: const Text('Retry')),
              );
            }
            if (data == null) return const LinearProgressIndicator();
            final unknown = data < 0;
            final n = unknown ? 0 : data;
            return Container(padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffe1e9f2)),boxShadow:const [BoxShadow(color:Color(0x09082847),blurRadius:10,offset:Offset(0,3))],borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [const Icon(Icons.layers_outlined,color:brand,size:21),const SizedBox(width:8),const Expanded(child:Text('Active Posts',style:TextStyle(fontFamily:PostTypeStyle.family,color:brand,fontSize:15,height:1.35,fontWeight:FontWeight.w600))),Text(unknown?'—/5':'$n/5',style:const TextStyle(fontFamily: PostTypeStyle.family, color:brand,fontWeight:FontWeight.w700,fontSize:18,height:1.22))]),
                const SizedBox(height:12),
                Row(children:[for(int i=0;i<5;i++) Expanded(child:Container(margin:EdgeInsets.only(right:i==4?0:6),height:8,decoration:BoxDecoration(color:!unknown&&i<n?_homeActionGold:const Color(0xffe2eaf2),borderRadius:BorderRadius.circular(8))))]),
                const SizedBox(height:8),
                Row(children:[Expanded(child:Text(unknown?'Waiting for updated activity…':n>=5?'Post limit reached':'${5-n} slots available',style:const TextStyle(color:brand,fontWeight:FontWeight.w600))),if(widget.onAction!=null)TextButton(style:TextButton.styleFrom(visualDensity:VisualDensity.compact),onPressed:()=>widget.onAction!('myPosts'),child:const Text('My Posts ›'))]),
                const SizedBox(height:6),
                const Text('Includes posts under review.',style:TextStyle(color:_homeSecondary,fontSize:12)),
              ]));
          }),
          const SizedBox(height: 16),
          profileGroup('Your community', [
          option(Icons.emoji_events_outlined,gold,'My Rewards','View points and badges',() => Navigator.push<void>(context,MaterialPageRoute(builder: (_) => RewardsPage(user: widget.user)))),
          option(Icons.person_add_alt_1_outlined,brand,'Invite Friends','Share Localby with friends',() => communityOpen(context, _BrandFrame(
            user: widget.user,
            avatar: avatarIndex(d['avatar']),
            onProfile: () => Navigator.of(context).popUntil((route) => route.isFirst),
            child: const InvitePage(),
          ))),
          ]),
          profileGroup('Account & Privacy', [
          option(Icons.settings_outlined,brand,'Account & Settings','Email, password and account',() => Navigator.push<void>(context,MaterialPageRoute(builder: (_) => AccountSettingsPage(user: widget.user, area: widget.area)))),
          option(Icons.privacy_tip_outlined,brand,'Privacy & Discovery','Manage your profile visibility',() async {await Navigator.push<void>(context,MaterialPageRoute(builder: (_) => DiscoveryPrivacyPage(user:widget.user,area:widget.area)));if(mounted)setState((){});}),
          option(Icons.block,brand,'Blocked Users','View or unblock members',()=>communityOpen(context,BlockedMembersPage(user:widget.user))),
          ]),
          profileGroup('Help & Information', [
          option(Icons.system_update_outlined,brand,'App Update','Check for the latest version',() => Navigator.push<void>(context,MaterialPageRoute(builder: (_) => const _LocalbyAppUpdatePage()))),
          option(Icons.support_agent,brand,'Contact Support','Get help from the Localby team',() => Navigator.push<void>(context,MaterialPageRoute(builder: (_) => SupportPage(user:widget.user)))),
          option(Icons.gavel_outlined,brand,'Legal & Policies','Terms, privacy and community guidelines',() => Navigator.push<void>(context,MaterialPageRoute(builder: (_) => const LegalPoliciesPage()))),
          ]),
          const SizedBox(height: 6), OutlinedButton.icon(onPressed: signingOut ? null : logout,icon: const Icon(Icons.logout),label: const Text('Log out')),
          const SizedBox(height: 8), const AppVersionLabel(),
        ])),
      ]));
    }));
}
// Modal selector keeps the profile form compact. IDs 0–7 remain legacy icons.
class IllustratedAvatarPicker extends StatefulWidget {
  const IllustratedAvatarPicker({super.key,required this.initial});
  final int initial;
  @override
  State<IllustratedAvatarPicker> createState() => IllustratedAvatarPickerState();
}
class IllustratedAvatarPickerState extends State<IllustratedAvatarPicker> {
  int? draft; late int section=studioId(widget.initial)?1:0;
  late int selected = widget.initial;
  String filter = 'All';
  // Stable zero-based offsets. L 01-16, C 17-32, D 33-44, F 45-56, G 57-70.
  static const maleOffsets = <int>{
    0, 1, 2, 3, 4, 8, 9, 10, 11,
    17, 19, 21, 22, 24, 25, 29, 31,
    32, 33, 34, 35, 40, 41,
    44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55,
  };
  @override
  Widget build(BuildContext context) {
    final ids = [for (var i = 0; i < illustratedAvatarCount; i++)
      if (filter == 'All' || (filter == 'Male' ? maleOffsets.contains(i) : !maleOffsets.contains(i))) avatarIcons.length + i];
    Widget tab(int i,String name,IconData icon){
      final active=section==i;
      return Expanded(child:Semantics(button:true,selected:active,child:Material(
       color:active?brand:Colors.transparent,borderRadius:BorderRadius.circular(12),
       child:InkWell(borderRadius:BorderRadius.circular(12),onTap:()=>setState(()=>section=i),child:Padding(
        padding:const EdgeInsets.symmetric(horizontal:4,vertical:13),child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
         Icon(icon,size:18,color:active?gold:brand),const SizedBox(width:5),
         Flexible(child:Text(name,textAlign:TextAlign.center,style:TextStyle(fontSize:13,fontWeight:FontWeight.w700,color:active?Colors.white:brand)))
        ]))))));
    }
    return FractionallySizedBox(heightFactor:.96,child:SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(12,8,12,8),child:Column(children:[
      Container(width:38,height:4,decoration:BoxDecoration(color:Colors.black12,borderRadius:BorderRadius.circular(8))),
      Row(children:[const Expanded(child:Text('Choose an Avatar',style:TextStyle(color:brand,fontSize:20,fontWeight:FontWeight.w800))),IconButton(tooltip:'Close avatar picker',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close))]),
      Container(margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(4),decoration:BoxDecoration(color:const Color(0xffeff3f8),borderRadius:BorderRadius.circular(16)),child:Row(children:[
        tab(0,'Local Avatars',Icons.grid_view_rounded),tab(1,'Create Avatar',Icons.auto_awesome)
      ])),
      if(section==0)...[
        SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: Row(children: [for (final item in const ['All', 'Male', 'Female']) Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(
          label: Text(item), selected: filter == item, selectedColor: const Color(0xFFFFE9B2),
          onSelected: (_) => setState(() => filter = item)))])),
        const SizedBox(height: 8),
        Expanded(child: GridView.builder(padding: const EdgeInsets.symmetric(vertical: 8),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 8, mainAxisSpacing: 10),
          itemCount: ids.length, itemBuilder: (context, i) {
            final id = ids[i];
            final active = selected == id;
            return Semantics(button: true, selected: active, label: 'Avatar ${id - avatarIcons.length + 1}',
              child: InkWell(customBorder: const CircleBorder(), onTap: () => setState(() => selected = id),
                child: LayoutBuilder(builder: (context, constraints) {
                  final diameter = math.min(constraints.maxWidth, constraints.maxHeight);
                  return Stack(alignment: Alignment.center, children: [
                    Container(width: diameter, height: diameter, padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: active ? gold : Colors.transparent, width: 2)),
                      child: LocalAvatar(index: id, radius: (diameter - 10) / 2)),
                    if (active) const Positioned(right: 2, bottom: 2, child: CircleAvatar(radius: 10, backgroundColor: brand, child: Icon(Icons.check, color: Colors.white, size: 13))),
                  ]);
                })));
          })),
        const SizedBox(height: 8),
        SizedBox(width:double.infinity,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:brand,foregroundColor:Colors.white,minimumSize:const Size(0,48)),onPressed:!ids.contains(selected)?null:()=>Navigator.pop(context,selected),child:const Text('Save Avatar'))),
      ],

      if(section==1)Expanded(child:AvatarStudio(initial:draft??selected,onDraft:(v)=>draft=v)),
    ]))));
  }
}

Map<String,dynamic> memberFields({required String name,required int avatar,required String gender,required bool showGender,required String bio,required String profileCity,required bool visible,Map<String,dynamic>? discovery})=>{
  if(profileCity.isNotEmpty)'profileCity':profileCity,
  'profileVisible':visible,'name':name,'avatar':avatar,
  'gender':showGender&&gender!='Prefer not to say'?gender:'',
  if(visible&&bio.isNotEmpty&&safePublicBio(bio))'publicBio':bio,
  'discoverable':discovery!=null,'city':discovery?['city']??'','area':discovery?['area']??''
};
// Search only filters the bundled directory; the sheet returns a tapped row.
final _profileCities = _indiaCities.where((row) {
  final c=row.$1;
  return c.length<=60 && safePublicBio(c) &&
    RegExp(r"^[\p{L}\p{M} .'-]+$",unicode:true).hasMatch(c) &&
    RegExp(r'\p{L}',unicode:true).hasMatch(c);
}).toList(growable:false);

String? _savedCity(Object? raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  final key=cityKey(raw);
  for(final row in _profileCities){
    if(cityKey(row.$1)==key)return row.$1;
  }
  return null;
}

class _ProfileCitySheet extends StatefulWidget {
  const _ProfileCitySheet();
  @override State<_ProfileCitySheet> createState()=>_ProfileCitySheetState();
}
class _ProfileCitySheetState extends State<_ProfileCitySheet> {
  String query='';
  List<_CityRow> rows=_profileCities;
  void filter(String input) {
    final key=cityKey(input);
    final starts=<_CityRow>[], others=<_CityRow>[];
    for(final row in _profileCities){
      final name=row.$1.toLowerCase();
      if(name.startsWith(key) || (key.isNotEmpty && 'gurgaon'.startsWith(key) && name=='gurugram')){
        starts.add(row);
      }else if(name.contains(key)) {
        others.add(row);
      }
    }
    setState((){query=key;rows=[...starts,...others];});
  }
  @override Widget build(BuildContext context)=>Padding(
    padding:EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(context).bottom),
    child:FractionallySizedBox(heightFactor:.85,child:Column(children:[
      ListTile(title:const Text('Select city',style:_savedHeading),
        trailing:IconButton(tooltip:'Close',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:TextField(
        autofocus:true,onChanged:filter,decoration:const InputDecoration(
          hintText:'Search city',prefixIcon:Icon(Icons.search)))),
      Expanded(child:rows.isEmpty?const Center(child:Text('No matching city found.')):
        ListView.builder(key:ValueKey(query),keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount:rows.length,itemBuilder:(ctx,index){
            final row=rows[index];
            return ListTile(title:Text(row.$1),subtitle:Text(row.$2),
              onTap:()=>Navigator.pop(ctx,row.$1));
          })),
    ])));
}

class EditLocalProfile extends StatefulWidget {
  const EditLocalProfile({super.key,required this.user,required this.data});
  final User user;
  final Map<String,dynamic> data;
  @override
  State<EditLocalProfile> createState() => _EditLocalProfileState();
}
class _EditLocalProfileState extends State<EditLocalProfile> {
  late final _parts=clean(widget.data['name'] as String? ?? authorName(widget.user)).split(' ');
  late final name=TextEditingController(text:widget.data['firstName'] as String? ?? _parts.first);
  late final surname=TextEditingController(text:widget.data['surname'] as String? ?? _parts.skip(1).join(' '));
  late String? city=_savedCity(widget.data['profileCity']);
  Future<void> selectCity() async {
    final selected=await showModalBottomSheet<String>(context:context,useSafeArea:true,
      isScrollControlled:true,backgroundColor:Colors.white,builder:(_)=>const _ProfileCitySheet());
    if(mounted && selected!=null)setState(()=>city=selected);
  }
  late final bio = TextEditingController(text: widget.data['bio'] as String? ?? '');
  late int avatar = avatarIndex(widget.data['avatar']);
  String gender = 'Prefer not to say';
  bool genderLoaded = false;
  DocumentReference<Map<String,dynamic>> get genderRef => FirebaseFirestore.instance.collection('localby_private_gender').doc(widget.user.uid);
  @override
  void initState() { super.initState(); loadGender(); }
  Future<void> loadGender() async {
    try {
      final d=(await genderRef.get()).data();
      final value=d?['gender'];
      if(mounted){setState((){
        gender=genderOptions.contains(value)?value as String:'Prefer not to say';
        genderLoaded=true;
      });}
    } catch (e) { if (mounted) message(context, errorText(e)); }
  }
  bool busy = false;
  @override
  void dispose() { name.dispose(); surname.dispose(); bio.dispose(); super.dispose(); }
  Future<void> chooseAvatar() async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final selected = await showModalBottomSheet<int>(context: context, isScrollControlled: true,
      useSafeArea: true, backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => IllustratedAvatarPicker(initial: avatar));
    if (!mounted || selected == null) return;
    setState(()=>busy=true);
    try{
      final shared=await _saveAvatar(widget.user,selected);
      if(mounted){setState(()=>avatar=selected);message(context,avatarSavedMessage(shared));}
    }on FirebaseException catch(e){if(mounted)message(context,_avatarFailure(e));}
    catch(e){if(mounted)message(context,errorText(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save() async {
    if (busy) return;
    final first=titleName(name.text),last=titleName(surname.text);
    if(first.isEmpty||last.isEmpty){message(context,'Enter both name and surname.');return;}
    final fullName='$first $last', about=bio.text.trim();
    if(containsAbuse(fullName)){message(context,'Please use a respectful name.');return;}
    if(!genderLoaded || !genderOptions.take(3).contains(gender)){
      message(context,'Please select a gender.');return;
    }
    final profileCity=city;
    if(profileCity==null || !_profileCities.any((row)=>row.$1==profileCity)){
      message(context,'Select a city from the list.');return;
    }
    final chosenAvatar=avatar;
    if(about.isNotEmpty&&!safePublicBio(about)){message(context,'Remove contact details and addresses from your shared bio.');return;}
    if (fullName.isEmpty || fullName.length > 60 || about.length > 160) { message(context,'Enter a name of 1–60 characters and a bio of up to 160 characters.'); return; }
    setState(() => busy = true);
    final db = FirebaseFirestore.instance;
    final ref = profileRef(widget.user.uid);
    try {
      await db.runTransaction<void>((tx) async {
        final public = await tx.get(publicMember(widget.user.uid));
        // Merge preserves legacy fields and reservations without creating new usernames.
        tx.set(ref,{'name':fullName,'firstName':first,'surname':last,'bio':about,
          'avatar':chosenAvatar,'profileCity':profileCity},SetOptions(merge:true));
        tx.set(_displayNameRef(widget.user.uid),{'name':fullName,'avatar':chosenAvatar});
        tx.set(genderRef,{'gender':gender,'showGender':true});
        final pub=public.data();
        final discover=pub?['discoverable']==true;
        tx.set(publicMember(widget.user.uid),memberFields(name:fullName,avatar:chosenAvatar,
          gender:gender,showGender:true,profileCity:profileCity,visible:true,
          bio:about,discovery:discover?pub:null));
      });
      _rememberOwnDisplayName(widget.user, fullName, avatar: chosenAvatar);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) { message(context,'Profile saved.'); Navigator.pop(context); }
    } catch(e) { if (mounted) message(context,errorText(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  static const fieldStyle=TextStyle(fontFamily:PostTypeStyle.family,fontSize:15,height:1.4,
    color:Color(0xff0f172a),fontWeight:FontWeight.w500);
  InputDecoration field(String label,{String? helper}) {
    final border=OutlineInputBorder(borderRadius:BorderRadius.circular(14),
      borderSide:const BorderSide(color:Color(0xffcad5e2)));
    return InputDecoration(labelText:label,filled:true,fillColor:Colors.white,
      labelStyle:fieldStyle.copyWith(color:const Color(0xff64748b),fontWeight:FontWeight.w400),
      floatingLabelStyle:fieldStyle.copyWith(fontSize:16,color:const Color(0xff475569)),
      border:border,enabledBorder:border,focusedBorder:border.copyWith(borderSide:const BorderSide(color:brand)),
      contentPadding:const EdgeInsets.symmetric(horizontal:15,vertical:14),
      helperText:helper,helperMaxLines:3,helperStyle:const TextStyle(fontSize:12,height:1.4,color:Color(0xff64748b)),
      counterStyle:const TextStyle(fontSize:12,height:1.4,color:Color(0xff64748b)));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    backgroundColor:const Color(0xfff8fafc),
    appBar:AppBar(backgroundColor:brand,foregroundColor:Colors.white,
      title:const Text('Edit Profile',style:TextStyle(fontFamily:PostTypeStyle.family,fontSize:20,height:1.3,fontWeight:FontWeight.w600))),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(20,14,20,24),
      keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,children:[
      Center(child:LocalAvatar(index:avatar,radius:42)),const SizedBox(height:8),
      const Text('Choose an avatar',textAlign:TextAlign.center,style:TextStyle(
        fontFamily:PostTypeStyle.family,fontSize:15,height:1.33,fontWeight:FontWeight.w600,color:brand)),
      const SizedBox(height:9),
      OutlinedButton(onPressed:busy?null:chooseAvatar,
        style:OutlinedButton.styleFrom(minimumSize:const Size.fromHeight(52),foregroundColor:brand,
          side:const BorderSide(color:Color(0xffcad5e2)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
        child:Row(children:[LocalAvatar(index:avatar,radius:17),const SizedBox(width:12),
          const Expanded(child:Text('Select Avatar',style:fieldStyle)),const Icon(Icons.expand_more)])),
      for(final item in [('Name',name),('Surname',surname)])...[
        const SizedBox(height:16),
        TextField(controller:item.$2,enabled:!busy,style:fieldStyle,textInputAction:TextInputAction.next,
          inputFormatters:[LengthLimitingTextInputFormatter(60)],
          textCapitalization:TextCapitalization.words,decoration:field(item.$1)),
      ],
      const SizedBox(height:16),
      if(genderLoaded) DropdownButtonFormField<String>(
        initialValue:genderOptions.take(3).contains(gender)?gender:null,
        style:fieldStyle,icon:const Icon(Icons.expand_more,color:brand),decoration:field('Gender',helper:'Members can see your gender.'),
        items:[for(final g in genderOptions.take(3)) DropdownMenuItem(value:g,child:Text(g))],
        onChanged:busy?null:(v){if(v!=null)setState(()=>gender=v);})
      else TextButton(onPressed:busy?null:loadGender,child:const Text('Reload profile details')),
      const SizedBox(height:16),
      Semantics(button:true,child:InkWell(onTap:busy?null:selectCity,child:InputDecorator(
        isEmpty:city==null,decoration:field('City',helper:'Members can see this city on your profile.')
          .copyWith(suffixIcon:const Icon(Icons.expand_more,color:brand)),
        child:Text(city??'',style:fieldStyle)))),
      const SizedBox(height:16),
      TextField(controller:bio,enabled:!busy,maxLength:160,maxLines:3,style:fieldStyle,
        decoration:field('Public bio (optional)',helper:'Visible to members. Avoid contact details.').copyWith(alignLabelWithHint:true)),
      const SizedBox(height:14),
      FilledButton(onPressed:busy||!genderLoaded?null:save,
        style:FilledButton.styleFrom(backgroundColor:const Color(0xff0b2545),foregroundColor:Colors.white,
          minimumSize:const Size.fromHeight(48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
        child:Text(busy?'Saving…':'Save profile',style:const TextStyle(fontFamily:PostTypeStyle.family,
          fontSize:16,height:1.35,fontWeight:FontWeight.w600))),
    ])));
}
class MyAnswersPage extends StatefulWidget {
  const MyAnswersPage({super.key,required this.user});
  final User user;
  @override
  State<MyAnswersPage> createState() => _MyAnswersPageState();
}
class _MyAnswersPageState extends State<MyAnswersPage> {
  final List<DocumentSnapshot<Map<String,dynamic>>> cursors = [];
  @override
  Widget build(BuildContext context) {
    Query<Map<String,dynamic>> q = ownContent('answers',widget.user.uid).orderBy('createdAt',descending:true);
    if (cursors.isNotEmpty) q=q.startAfterDocument(cursors.last);
    return Scaffold(appBar:AppBar(title:const Text('My Replies')),body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:q.limit(50).snapshots(),builder:(context,snap){
      if(snap.hasError)return Center(child:Text(errorText(snap.error!)));
      if(!snap.hasData)return const Center(child:CircularProgressIndicator());
      final docs=snap.data!.docs;
      return Column(children:[Expanded(child:docs.isEmpty?const Center(child:Text('No replies on this page.')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:docs.length,itemBuilder:(context,i){
        final doc=docs[i];final data=doc.data();final parent=doc.reference.parent.parent;
        if(_hiddenMessage(data,widget.user.uid))return const SizedBox.shrink();
        return Card(color:Colors.white,child:ListTile(title:Text(data['unsent']==true?'Message unsent':'${data['text'] ?? ''}'),subtitle:Text(replyTimeLabel(data['createdAt'])),trailing:IconButton(tooltip:'Open post if available',icon:const Icon(Icons.open_in_new),onPressed:parent==null?null:()=>Navigator.push<void>(context,MaterialPageRoute(builder:(_)=>AnswersPage(question:parent,user:widget.user))))));
      })),Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[TextButton(onPressed:cursors.isEmpty?null:()=>setState(()=>cursors.removeLast()),child:const Text('Previous')),Text('Page ${cursors.length+1}'),TextButton(onPressed:docs.length<50?null:()=>setState(()=>cursors.add(docs.last)),child:const Text('Next'))])]);
    }));
  }
}
class RewardsPage extends StatefulWidget {
  const RewardsPage({super.key,required this.user});
  final User user;
  @override
  State<RewardsPage> createState()=>_RewardsPageState();
}
class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({super.key,required this.user,this.area});
  final Area? area;
  final User user;
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Account & Settings')),body:ListView(padding:const EdgeInsets.all(16),children:[
    Card(child:ListTile(leading:const Icon(Icons.email_outlined,color:brand),title:Text(user.email??''),subtitle:Text(user.emailVerified?'Email verified':'Email not verified'))),
    Card(child:ListTile(leading:const Icon(Icons.lock_reset,color:brand),title:const Text('Change password'),subtitle:const Text('Send a password reset link to your email'),onTap:()=>Navigator.push<void>(context,MaterialPageRoute(builder:(_)=>ResetPasswordPage(initialEmail:user.email??'',fromAccount:true))))),
    Card(child:ListTile(leading:const Icon(Icons.privacy_tip_outlined,color:brand),title:const Text('Privacy & data'),onTap:()=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Privacy & data'),content:const Text('Your email and profile details are private in the app. Your display name, posts and replies are shared with other verified members as applicable. Selected city and area determine your feed; exact GPS coordinates are not posted. Your selected area is stored on this device. Do not share private information in posts.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))])))),
    Card(child:ListTile(leading:const Icon(Icons.settings_outlined,color:brand),title:const Text('App permissions'),subtitle:const Text('Manage location access in Android settings'),onTap:() async {try{await Geolocator.openAppSettings();}catch(e){if(context.mounted)message(context,errorText(e));}})),
  ]));
}
class SupportPage extends StatefulWidget {
  const SupportPage({super.key,required this.user});
  final User user;
  @override
  State<SupportPage> createState()=>_SupportPageState();
}
class _SupportPageState extends State<SupportPage> {
  final text=TextEditingController(); bool busy=false;
  @override
  void dispose(){text.dispose();super.dispose();}
  Future<void> send() async {final body=text.text.trim();if(busy||body.length<5||body.length>500){if(!busy)message(context,'Enter 5–500 characters.');return;}setState(()=>busy=true);try{await FirebaseFirestore.instance.collection('localby_support').add({'uid':widget.user.uid,'text':body,'createdAt':FieldValue.serverTimestamp()});if(mounted && ModalRoute.of(context)?.isCurrent == true){text.clear();message(context,'Feedback submitted successfully');Navigator.pop(context);}}catch(e){if(mounted)message(context,errorText(e));}finally{if(mounted)setState(()=>busy=false);}}
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Contact Support')),body:ListView(padding:const EdgeInsets.all(20),children:[const Text('Tell us about a problem or suggest an improvement. Your feedback helps us make Localby better.'),const SizedBox(height:16),TextField(style:const TextStyle(fontFamily:PostTypeStyle.family),controller:text,maxLength:500,maxLines:5,enabled:!busy,decoration:const InputDecoration(labelText:'Your feedback')),FilledButton(style:FilledButton.styleFrom(backgroundColor:_homeActionGold,foregroundColor:_goldInk,textStyle:const TextStyle(fontFamily:PostTypeStyle.family,fontSize:14,fontWeight:FontWeight.w700)),onPressed:busy?null:send,child:Text(busy?'Sending…':'Send feedback'))]));
}
// Neighborhood labels only; never use street, building name or house number.
List<Area> detectedNeighborhoods(List<geo.Placemark> places) {
  final result = <String, Area>{};
  for (final p in places) {
    var city = clean(p.locality ?? '');
    final district = clean(p.subAdministrativeArea ?? '');
    if (city.isEmpty) city = district;
    if (cityKey(city) == 'gurugram') city = 'Gurugram';
    if (!safeNeighborhood(city)) continue;
    void add(String name, String town) {
      if (!safeNeighborhood(name) || !safeNeighborhood(town) || cityKey(name) == cityKey(town)) return;
      final a = Area(town, name);
      result.putIfAbsent(a.key, () => a);
    }
    final sub = clean(p.subLocality ?? '');
    // Prefer explicitly named sectors, while retaining other locality candidates.
    for (final text in [sub, p.thoroughfare ?? '', p.street ?? '']) {
      final block = RegExp(r'\b(?:block[\s-]+([a-z])|([a-z])[\s-]+block)\b',caseSensitive:false).firstMatch(text);
      if(block!=null)add('${(block.group(1)??block.group(2))!.toUpperCase()} Block',city);
      final match = RegExp(r'\bsector[\s-]*(\d+[a-z]?)\b', caseSensitive: false).firstMatch(text);
      if (match != null) add('Sector ${match.group(1)!.toUpperCase()}', city);
    }
    if (sub.isNotEmpty && !RegExp(r'^\d|\b(?:road|street|lane|building|tower|floor)\b', caseSensitive: false).hasMatch(sub)) { add(sub, city); }
  }
  final areas = result.values.toList();
  return [...areas.where((a)=>RegExp(r'^[A-Z] Block$').hasMatch(a.name)),...areas.where((a) => a.name.startsWith('Sector ')), ...areas.where((a) => !a.name.startsWith('Sector ')&&!RegExp(r'^[A-Z] Block$').hasMatch(a.name))];
}

// Automatic detection presents just the highest-ranked existing neighborhood match.
Area? bestDetectedNeighborhood(List<geo.Placemark> places) {
  final matches = detectedNeighborhoods(places);
  return matches.isEmpty ? null : matches.first;
}

class LocationSearchPage extends StatefulWidget {
  const LocationSearchPage({super.key, this.initial, this.suggestions = const [], required this.title, this.note, this.showPrevious = true, this.forPost = false});
  final Area? initial;
  final List<Area> suggestions;
  final bool showPrevious, forPost;
  final String title;
  final String? note;
  @override State<LocationSearchPage> createState() => _LocationSearchPageState();
}
class _LocationSearchPageState extends State<LocationSearchPage> {
  final query = TextEditingController();
  List<Area> results = [];
  bool busy = false;
  String? failure;
  @override void dispose() { query.dispose(); super.dispose(); }
  Future<void> search() async {
    final text = clean(query.text);
    if (text.isEmpty || busy) return;
    setState(() { busy = true; failure = null; results = []; });
    try {
      final lookup = widget.initial != null && RegExp(r'^sector[\s-]*\d+[a-z]?$', caseSensitive: false).hasMatch(text) ? '$text, ${widget.initial!.city}' : text;
      final points = await geo.Geocoding().locationFromAddress('$lookup, India').timeout(const Duration(seconds: 20));
      final found = <String, Area>{};
      for (final point in points.take(3)) {
        final places = await geo.Geocoding().placemarkFromCoordinates(point.latitude, point.longitude).timeout(const Duration(seconds: 12));
        for (final a in detectedNeighborhoods(places)) {
          found.putIfAbsent(a.key, () => Area(a.city, a.name,
              point: maps.LatLng(point.latitude, point.longitude)));
        }

      }
      if (!mounted) return;
      setState(() { results = found.values.toList(); if (results.isEmpty) failure = 'No reliable neighborhood found. Enter area manually.'; });
    } catch (_) { if (mounted) setState(() => failure = 'Address lookup failed. Try area and city together, or enter manually.'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> manual() async {
    final picked = await showDialog<Area>(context: context, builder: (_) => AreaDialog(initial: widget.showPrevious ? widget.initial : null, forPost: widget.forPost));
    if (mounted && picked != null && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, picked);
  }
  Widget item(Area a) => Card(elevation: 0, color: Colors.white, margin: const EdgeInsets.only(bottom: 5), child: ListTile(dense: true, leading: const Icon(Icons.location_on_outlined, color: brand), title: Text(a.label, style: widget.forPost ? _postChoiceStyle : const TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.pop(context, a)));
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: query, style: widget.forPost ? _postChoiceStyle : null, textInputAction: TextInputAction.search, onSubmitted: (_) => search(), decoration: InputDecoration(hintText: 'Search area, sector or locality', hintStyle: widget.forPost ? _postChoiceStyle.copyWith(color: _muted) : null, prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(onPressed: busy ? null : search, icon: const Icon(Icons.arrow_forward, color: brand)))),
      const SizedBox(height: 12),
      Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFFEDF3F9), borderRadius: BorderRadius.circular(16)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.my_location, color: brand, size: 28), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Find your neighborhood', style: TextStyle(color: brand, fontWeight: FontWeight.bold)), const SizedBox(height: 5), Text(widget.note ?? 'Search by colony, village, sector or city. Do not enter your exact home address.')]))])),
      if (busy) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
      if (failure != null) Padding(padding: const EdgeInsets.all(8), child: Text(failure!, style: const TextStyle(color: Colors.red))),
      if (results.isNotEmpty) ...[const SizedBox(height: 16), const Text('Search results', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 8), for (final a in results) item(a)],
      if (widget.suggestions.isNotEmpty) ...[const SizedBox(height: 16), const Text('Detected areas', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 8), for (final a in widget.suggestions) item(a)],
      if (widget.showPrevious && widget.initial != null && widget.suggestions.isEmpty) ...[const SizedBox(height: 16), const Text('Previously selected area', style: TextStyle(fontWeight: FontWeight.bold)), item(widget.initial!)],
      const SizedBox(height: 14), OutlinedButton.icon(onPressed: busy ? null : manual, icon: const Icon(Icons.edit_location_alt_outlined), label: Text('Enter area manually',style: widget.forPost ? _postChoiceStyle : null)),
    ])),
  );
}

// Reply controls, private threads and version information.

class AppVersionLabel extends StatefulWidget {
  const AppVersionLabel({super.key});
  @override State<AppVersionLabel> createState()=>_AppVersionLabelState();
}
class _AppVersionLabelState extends State<AppVersionLabel>{
  late final Future<PackageInfo> info=PackageInfo.fromPlatform();
  @override Widget build(BuildContext context)=>FutureBuilder<PackageInfo>(future:info,builder:(context,s)=>Text(s.hasData?'Localby V${s.data!.version} · Build ${s.data!.buildNumber} · Test build':'Localby · Test build',textAlign:TextAlign.center,style:const TextStyle(color:Colors.black54,fontSize:12)));
}

bool _hiddenMessage(Map<String,dynamic> data,String uid) {
  final hidden = data['hiddenFor'];
  return data['unsent']==true || (hidden is Map && hidden[uid]==true);
}

class ReplyMenu extends StatelessWidget {
  const ReplyMenu({super.key,required this.user,required this.ref,required this.data,this.questionOwner=false});
  final User user;
  final DocumentReference<Map<String,dynamic>> ref;
  final Map<String,dynamic> data;
  final bool questionOwner;
  bool get canDelete => !_hiddenMessage(data,user.uid);
  bool _within(int minutes) {
    final stamp=data['createdAt'];
    return canDelete && data['uid']==user.uid && stamp is Timestamp &&
        DateTime.now().isBefore(stamp.toDate().add(Duration(minutes:minutes)));
  }
  bool get canEdit => _within(15);
  bool get canUnsend => _within(60);

  Future<void> _unsend() async {
    const change = <String, dynamic>{'text': '', 'unsent': true};
    // Keep the root document and its linked replies intact.
    try {
      await ref.update(change);
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;

      // Refresh stale verification claims once. A second device may have
      // already cleared the message while the confirmation was open.
      final active = FirebaseAuth.instance.currentUser;
      if (active == null || active.uid != user.uid) rethrow;
      await active.getIdToken(true).timeout(const Duration(seconds: 12));
      if (FirebaseAuth.instance.currentUser?.uid != active.uid) rethrow;
      final latest = await ref.get(const GetOptions(source: Source.server));
      final current = latest.data();
      if (current == null) return;
      if (current['uid'] != active.uid ||
          FirebaseAuth.instance.currentUser?.uid != active.uid) {
        rethrow;
      }
      if (current['unsent'] == true) return;
      await ref.update(change);
    }
  }

  Future<void> action(BuildContext context,String value) async {
    if(value=='unsend'){
      if(!canUnsend){message(context,'The 1-hour unsend window has ended.');return;}
      final recipient=ScaffoldMessenger.of(context);
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Unsend message?'),
        content:const Text('Remove this message from both sides? It may already have been seen in a notification.'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Unsend')),
        ]));
      if(ok!=true || !context.mounted || FirebaseAuth.instance.currentUser?.uid!=user.uid)return;
      try{
        await _unsend();
      } catch (error) {
        if (!recipient.mounted) return;
        final denied = error is FirebaseException && error.code == 'permission-denied';
        if (denied) {
          debugPrint('Unsend denied by Firestore (${Firebase.app().options.projectId}, ${ref.parent.id}).');
        }
        final detail = denied
            ? 'You don’t have permission to remove this message.'
            : errorText(error);
        recipient.showSnackBar(SnackBar(content: Text('Could not unsend. $detail')));
      }
      return;
    }
    if(value=='report'){await reportContent(context,user,ref.path);return;}
    if(value=='block'){await toggleBlock(context,user,data['uid'] as String,false);return;}
    if(FirebaseAuth.instance.currentUser?.uid!=user.uid)return;
    if(value=='delete' ? !canDelete : data['uid']!=user.uid)return;
    try{
      if(value=='delete'){
        final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delete message?'),content:const Text('Hide this message only for you? Other people will still see it.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));
        if(ok==true && context.mounted && FirebaseAuth.instance.currentUser?.uid==user.uid) {
          await ref.update({FieldPath(['hiddenFor',user.uid]):true});
        }
      }else if(value=='edit'){
        String text=data['text'] as String? ?? '';
        final edited=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Edit message'),content:TextFormField(initialValue:text,maxLength:500,maxLines:4,onChanged:(v)=>text=v),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,text.trim()),child:const Text('Save'))]));
        if(edited==null||edited==data['text'])return;
        if(edited.isEmpty||edited.length>500||containsAbuse(edited)){if(context.mounted)message(context,'Enter an appropriate reply of 1–500 characters.');return;}
        if(!canEdit){if(context.mounted)message(context,'The 15-minute edit window has ended.');return;}
        await _checkLocalbyText(edited);
        await ref.update({'text':edited,'editedAt':FieldValue.serverTimestamp()});
      }
    }catch(e){if(context.mounted)message(context,errorText(e));}
  }
  @override Widget build(BuildContext context)=>PopupMenuButton<String>(tooltip:'Reply options',onSelected:(v)=>action(context,v),itemBuilder:(_)=>[
    if(canUnsend)const PopupMenuItem(value:'unsend',child:Text('Unsend')),
    if(canEdit) const PopupMenuItem(value:'edit',child:Text('Edit')),
    if(canDelete) const PopupMenuItem(value:'delete',child:Text('Delete for me')),
    if(data['uid']!=user.uid)...[const PopupMenuItem(value:'report',child:Text('Report reply')),if(data['uid'] is String)const PopupMenuItem(value:'block',child:Text('Block member'))],
  ]);
}

// Location selection is explicit; no saved area or GPS result is auto-confirmed.
class ConfirmLocationPage extends StatelessWidget {
  const ConfirmLocationPage({super.key, this.previous, required this.forPost, this.forBrowse=false});
  final bool forBrowse;
  final Area? previous;
  final bool forPost;
  @override Widget build(BuildContext context) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return NeighborhoodMapPicker(previous: previous, forPost: forPost, forBrowse:forBrowse);
    }
    return _FallbackLocationPage(previous: previous, forPost: forPost, forBrowse:forBrowse);
  }
}

class _FallbackLocationPage extends StatefulWidget {
  const _FallbackLocationPage({this.previous, required this.forPost,this.forBrowse=false});
  final bool forBrowse;
  final Area? previous;
  final bool forPost;
  @override State<_FallbackLocationPage> createState() => _FallbackLocationPageState();
}
class _FallbackLocationPageState extends State<_FallbackLocationPage> {
  bool busy = false;
  String? status;
  Position? position;
  Area? selected;
  @override void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) detect(); });
  }
  Future<void> detect() async {
    if (busy) return;
    setState(() { busy = true; status = 'Finding your current location…'; position = null; selected = null; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('Turn on phone location (GPS), then retry.');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) throw Exception('Allow precise location in App settings, then retry.');
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) throw Exception('Location permission is needed for GPS. You can select your area manually.');
      Position? best;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final fix = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 15)));
          if (DateTime.now().difference(fix.timestamp).abs() <= const Duration(seconds: 30) && fix.accuracy.isFinite && fix.accuracy > 0 && (best == null || fix.accuracy < best.accuracy)) best = fix;
          if (best != null && best.accuracy <= 50) break;
        } catch (_) { if (attempt == 1 && best == null) rethrow; }
        if (!mounted) return;
      }
      if (!mounted) return;
      final fix = best;
      if (fix == null) throw Exception('No recent GPS fix. Retry outdoors or select your area manually.');
      setState(() { position = fix; status = 'Looking up your area…'; });
      final places = await geo.Geocoding().placemarkFromCoordinates(fix.latitude, fix.longitude).timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final found = bestDetectedNeighborhood(places);
      setState(() {
        selected = found;
        status = found == null ? 'No reliable area found. Search or enter your area.' : fix.accuracy > 100 ? 'GPS accuracy is low. Verify your sector or search manually.' : 'Check the selected area before confirming. Address labels may not match sector boundaries.';
      });
    } catch (e) { if (mounted) setState(() => status = errorText(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> searchArea() async {
    final value = await Navigator.push<Area>(context, MaterialPageRoute(builder: (_) => LocationSearchPage(initial: widget.previous, showPrevious: false, title: 'Search area', note: 'Search with your sector and city. Verify the area before continuing.')));
    if (mounted && value != null) setState(() => selected = value);
  }
  Future<void> manualArea() async {
    final value = await showDialog<Area>(context: context, builder: (_) => const AreaDialog(hint: 'Enter your current sector and city.'));
    if (mounted && value != null) setState(() => selected = value);
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.forBrowse?'Search Area':widget.forPost ? 'Confirm posting location' : 'Update location')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      const Icon(Icons.location_on_outlined, color: brand, size: 48),
      const SizedBox(height: 8),
      Text(widget.forBrowse?'Choose an area to browse. Your saved home location will not change.':widget.forPost ? 'Select your current area before posting.' : 'Choose your current neighborhood.', textAlign: TextAlign.center),
      if (widget.previous != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('Previously saved: ${widget.previous!.label}', textAlign: TextAlign.center)),
      if (busy) const LinearProgressIndicator(),
      if (status != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(status!)),
      if (position != null) Text('GPS accuracy: approximately ${position!.accuracy.round()} m'),
      OutlinedButton.icon(onPressed: busy ? null : detect, icon: const Icon(Icons.my_location), label: const Text('Detect my location again')),
      OutlinedButton.icon(onPressed: busy ? null : searchArea, icon: const Icon(Icons.search), label: const Text('Search sector / area')),
      OutlinedButton.icon(onPressed: busy ? null : manualArea, icon: const Icon(Icons.edit_location_alt_outlined), label: const Text('Enter area manually')),
      TextButton(onPressed: busy ? null : () async { await Geolocator.openLocationSettings(); }, child: const Text('Phone location settings')),
      TextButton(onPressed: busy ? null : () async { await Geolocator.openAppSettings(); }, child: const Text('App permission settings')),
      if (selected != null) Card(child: ListTile(leading: const Icon(Icons.check_circle, color: brand), title: Text(selected!.label), subtitle: const Text('Selected area – verify before confirming'))),
      const SizedBox(height: 10),
      FilledButton(style:FilledButton.styleFrom(backgroundColor:_homeActionGold,foregroundColor:_goldInk,textStyle:const TextStyle(fontFamily:PostTypeStyle.family,fontSize:14,fontWeight:FontWeight.w700)),onPressed: busy || selected == null ? null : () => Navigator.pop(context, selected), child: Text(widget.forBrowse?'Confirm Location':widget.forPost ? 'Confirm & continue' : 'Confirm location')),
      Text(widget.forBrowse?'Browsing only; no saved location changes.':'Only your selected neighborhood is saved; exact GPS coordinates are not published.', textAlign: TextAlign.center),
    ])),
  );
}

bool activePost(Map<String,dynamic> d) =>
    d['planClosed'] != true && !const <String>['rejected','removed','expired','deleted'].contains(d['status']);

final _reconnected = ValueNotifier<int>(0);
class _NetworkView extends StatefulWidget {
  const _NetworkView({required this.child});
  final Widget child;
  @override State<_NetworkView> createState() => _NetworkViewState();
}
class _NetworkViewState extends State<_NetworkView> {
  StreamSubscription<dynamic>? subscription;
  bool offline = false;
  @override void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      subscription = const EventChannel('localby/network').receiveBroadcastStream().listen((online) {
        if (!mounted || offline == (online == false)) return;
        setState(() => offline = online == false);
        if (!offline) _reconnected.value++;
      }, onError: (Object e) => debugPrint('Network monitor: ${e.runtimeType}'));
    }
  }
  @override void dispose() { subscription?.cancel(); super.dispose(); }
  @override Widget build(BuildContext context) => Column(children: [
    Expanded(child: widget.child),
    if (offline) Material(color: brand, child: SafeArea(top: false, child: Container(
      padding: const EdgeInsets.all(8), alignment: Alignment.center, width: double.infinity,
      child: const Text('No internet connection', style: TextStyle(color: Colors.white))))),
  ]);
}

