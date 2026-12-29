part of 'main.dart';

// Only the display name and selected avatar ID are shared, never the private profile document.
DocumentReference<Map<String, dynamic>> _displayNameRef(String uid) =>
    FirebaseFirestore.instance.collection('localby_display_names').doc(uid);

String? _usableDisplayName(Object? value) =>
    value is String && value.trim().isNotEmpty && value.length <= 60 && !containsAbuse(value)
        ? value.trim() : null;

/// One lookup per distinct author within a cache window (including missing docs).
/// No snapshot listeners, no per-message writes, no profile collection scans.
class _AuthorCache<T> {
  _AuthorCache(this.fetch, {DateTime Function()? clock,
      this.ttl = const Duration(minutes: 5), this.capacity = 256})
      : clock = clock ?? DateTime.now;
  final Future<T?> Function(String uid) fetch;
  final DateTime Function() clock;
  final Duration ttl;
  final int capacity;
  String? _viewer;
  final _entries = <String, ({DateTime expires, Future<T?> value})>{};

  void clear()=>_entries.clear();
  void _scope(String viewer) {
    if (_viewer != viewer) {
      _entries.clear();
      _viewer = viewer;
    }
  }

  void _store(String uid, Future<T?> value) {
    _entries.remove(uid);
    if (_entries.length >= capacity && _entries.isNotEmpty) {
      _entries.remove(_entries.keys.first);
    }
    _entries[uid] = (expires: clock().add(ttl), value: value);
  }

  Future<T?> lookup(String viewer, String uid) {
    _scope(viewer);
    final existing = _entries[uid];
    if (existing != null && clock().isBefore(existing.expires)) {
      return existing.value;
    }
    final future = _read(uid);
    _store(uid, future);
    return future;
  }

  Future<T?> _read(String uid) async {
    try { return await fetch(uid); }
    catch (_) { return null; } // Preserve the stored author when offline/denied.
  }

  void remember(String viewer, String uid, T? value) {
    _scope(viewer);
    _store(uid, Future<T?>.value(value));
  }
}

// Retain the name-only cache API for existing callers and tests.
class DisplayNameCache extends _AuthorCache<String> {
  DisplayNameCache(Future<String?> Function(String uid) fetch,
      {super.clock, super.ttl, super.capacity})
      : super((uid) async => _usableDisplayName(await fetch(uid)));
  @override
  void remember(String viewer, String uid, String? value) =>
      super.remember(viewer, uid, _usableDisplayName(value));
}

class _SharedAuthor {
  const _SharedAuthor(this.name, this.avatar);
  final String? name;
  final int? avatar;
}

int? _sharedAvatarIndex(Object? value) => value is int && value >= 0 &&
    (value < avatarIcons.length + illustratedAvatarCount || studioId(value)) ? value : null;

final _sharedAuthors = _AuthorCache<_SharedAuthor>((uid) async {
  final data = (await _displayNameRef(uid).get()).data();
  if (data == null) return null;
  return _SharedAuthor(_usableDisplayName(data['name']), _sharedAvatarIndex(data['avatar']));
});
final _displayNameRevision = ValueNotifier<int>(0);

void _rememberOwnDisplayName(User user, String name, {required int avatar}) {
  if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
  _sharedAuthors.remember(user.uid, user.uid, _SharedAuthor(_usableDisplayName(name), avatar));
  _displayNameRevision.value++;
}

// Retry on feed startup and profile refresh. Each transaction re-reads the
// current avatar so a delayed sync cannot overwrite a newer selection.
Future<bool> _syncOwnDisplayName(User user) async {
  if(FirebaseAuth.instance.currentUser?.uid!=user.uid)return false;
  Future<bool> sync(bool member) async {
    try {
      return await FirebaseFirestore.instance.runTransaction<bool>((tx)async{
        final profile=await tx.get(profileRef(user.uid));
        final data=profile.data();
        if(data==null)return true;
        final avatar=_sharedAvatarIndex(data['avatar']);
        if(avatar==null)return false;
        final ref=member?publicMember(user.uid):_displayNameRef(user.uid);
        final shared=await tx.get(ref);
        if(member){
          if(shared.exists&&shared.data()?['avatar']!=avatar)tx.update(ref,{'avatar':avatar});
        }else{
          final name=data['name'];
          if(_usableDisplayName(name)==null)return false;
          if(shared.data()?['name']!=name||shared.data()?['avatar']!=avatar){
            tx.set(ref,{'name':name,'avatar':avatar});
          }
        }
        return true;
      });
    }catch(e){
      _pushLog(member?'member avatar sync':'author avatar sync',e);
      return false;
    }
  }
  final result=await Future.wait([sync(false),sync(true)]).timeout(
    const Duration(seconds:8),onTimeout:()=>[false,false]);
  return result.every((ok)=>ok);
}

class _SyncedIdentity extends StatelessWidget {
  const _SyncedIdentity({required this.viewer, required this.uid, required this.builder});
  final User viewer;
  final Object? uid;
  final Widget Function(_SharedAuthor?) builder;
  @override
  Widget build(BuildContext context) {
    final member = uid;
    if (member is! String || member.isEmpty || member.contains('/')) return builder(null);
    return ValueListenableBuilder<int>(valueListenable: _displayNameRevision,
      builder: (context, revision, child) => FutureBuilder<_SharedAuthor?>(
        key: ValueKey('${viewer.uid}:$member'),
        future: _sharedAuthors.lookup(viewer.uid, member),
        builder: (context, snapshot) => builder(snapshot.data)));
  }
}

class SyncedAuthor extends StatelessWidget {
  const SyncedAuthor({super.key, required this.viewer, required this.uid,
    required this.fallback, required this.builder});
  final User viewer;
  final Object? uid;
  final String fallback;
  final Widget Function(String name) builder;
  @override
  Widget build(BuildContext context) => _SyncedIdentity(viewer: viewer, uid: uid,
    builder: (identity) => builder(identity?.name ?? _usableDisplayName(fallback) ?? 'Member'));
}

class SyncedAvatar extends StatelessWidget {
  const SyncedAvatar({super.key, required this.viewer, required this.uid,
    required this.fallback, this.radius = 19});
  final User viewer;
  final Object? uid;
  final String fallback;
  final double radius;
  @override
  Widget build(BuildContext context) => _SyncedIdentity(viewer: viewer, uid: uid,
    builder: (identity) {
      final avatar = identity?.avatar;
      if (avatar != null) return LocalAvatar(index: avatar, radius: radius);
      final name = identity?.name ?? _usableDisplayName(fallback) ?? 'Member';
      return CircleAvatar(radius: radius, backgroundColor: const Color(0xFFE8EFF6),
        child: Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
          style: const TextStyle(color: brand, fontWeight: FontWeight.bold, fontSize: 12)));
    });
}


// A nested profile tap takes priority over the surrounding conversation card.
class MemberProfileLink extends StatelessWidget {
  const MemberProfileLink({
    super.key,
    required this.viewer,
    required this.uid,
    required this.child,
    this.sourcePost,
    this.enabled = true,
  });

  final User viewer;
  final Object? uid;
  final Widget child;
  final DocumentReference<Map<String, dynamic>>? sourcePost;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final member = uid;
    if (!enabled || member is! String || member.trim().isEmpty ||
        member.contains('/')) {
      return child;
    }
    return Semantics(
      button: true,
      hint: member == viewer.uid ? 'My Profile' : 'View member profile',
      child: InkWell(
        onTap: () => communityOpen(context, PublicMemberPage(
          user: viewer, uid: member, sourcePost: sourcePost,
        )),
        child: child,
      ),
    );
  }
}
