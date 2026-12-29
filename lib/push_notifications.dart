part of 'main.dart';

final pushNavigator = GlobalKey<NavigatorState>();
StreamSubscription<RemoteMessage>? _openedSubscription;
bool _initialPushChecked=false;
final pushMessenger = GlobalKey<ScaffoldMessengerState>();
StreamSubscription<String>? _registrationSubscription;
Timer? _pushRetry;
int _pushRetryCount = 0;
bool _registering = false;
bool _signingOut = false;
String? _registeredFid;
final _pushLifecycle = _PushLifecycle();
class _PushLifecycle extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final uid = _pushUid;
    if (state == AppLifecycleState.resumed && uid != null && !_signingOut) {
      _pushRetryCount = 0;
      if (_badgeState.value.$1 == uid) {
        _badge(uid, _badgeState.value.$2, force:true);
      }
      unawaited(pushSyncQuiet(uid));
    }
  }
}

bool _pushCurrent(String uid) => !_signingOut && _pushUid == uid && FirebaseAuth.instance.currentUser?.uid == uid;
void _pushLog(String operation, Object error) {
  // Never log raw device identifiers, notification content or user data.
  debugPrint('Localby push $operation failed: ${error is FirebaseException ? error.code : error.runtimeType}');
}

Future<String> _registerFid(FirebaseMessaging fcm) async {
  final result = Completer<String>();
  final subscription = fcm.onRegistered.listen((fid) {
    if (!result.isCompleted && fid.isNotEmpty) { result.complete(fid); }
  }, onError: (Object error, StackTrace stack) {
    if (!result.isCompleted) { result.completeError(error, stack); }
  });
  _registering = true;
  try {
    // Attach the stream listener before register(). Wait for the registration
    // event, not just completion of the native method call.
    await Future.wait<void>([
      result.future.then<void>((_) {}),
      fcm.register(),
    ], eagerError: true).timeout(const Duration(seconds: 25));
    return await result.future;
  } finally {
    _registering = false;
    await subscription.cancel();
  }
}

// Only suppress foreground popups for the exact conversation currently open.
// The stored notification inbox and background delivery remain unchanged.
final _openDirectChats = <_DirectConversationState>{};
bool _isOpenReplyChat(RemoteMessage message, String uid) {
  final path = message.data['questionPath'];
  final answerId = message.data['answerId'];
  if (message.data['recipientUid'] != uid || path is! String ||
      answerId is! String || answerId.isEmpty || answerId.contains('/')) {
    return false;
  }
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
    return false;
  }
  final answerPath = '$path/answers/$answerId';
  return _openDirectChats.any((chat) => chat._showsReplyChat(uid, answerPath));
}

StreamSubscription<RemoteMessage>? _messageSubscription;
String? _pushUid;
Future<void> _pushQueue = Future<void>.value();
const _pushFields = <String,String>{'help':'Local Help','services':'Services','plans':"Let's Go",'learn':learnTeach,'replies':'Message notifications'};
DocumentReference<Map<String,dynamic>> _notificationPrefs(String uid) => FirebaseFirestore.instance.collection('localby_notification_preferences').doc(uid);
String _pushPrefix(String uid) => 'lucalby_${uid}_push_';
Future<String> _deviceId(SharedPreferences prefs) async {
  final existing = prefs.getString('localby_push_installation');
  if (existing != null) return existing;
  final random = math.Random.secure();
  final id = List.generate(24, (_) => random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
  await prefs.setString('localby_push_installation',id);
  return id;
}
Future<DocumentReference<Map<String,dynamic>>> _pushRef(String uid, SharedPreferences prefs) async => FirebaseFirestore.instance.collection('localby_push_devices').doc('${uid}_${await _deviceId(prefs)}');
Future<void> _serializePush(Future<void> Function() work) {
  final next = _pushQueue.then((_) => work());
  _pushQueue = next.catchError((Object _) {});
  return next;
}
String? _lastRegistration;
DateTime? _lastSync;
Future<void> pushSync(String uid, {bool ask = false, String? registeredFid}) => _serializePush(() async {
  if (!_pushCurrent(uid)) return;
  final prefs = await SharedPreferences.getInstance();
  final prefix = _pushPrefix(uid);
  final ref = await _pushRef(uid, prefs);
  final fcm = FirebaseMessaging.instance;
  final settings = ask ? await fcm.requestPermission() : await fcm.getNotificationSettings();
  if (!_pushCurrent(uid)) return;
  if (settings.authorizationStatus != AuthorizationStatus.authorized && settings.authorizationStatus != AuthorizationStatus.provisional) {
    _lastRegistration=null;
    await ref.delete();
    await prefs.setBool('${prefix}enabled', false);
    if (ask) throw Exception('Allow notifications in Android settings, then try again.');
    return;
  }
  final fid = registeredFid ?? await _registerFid(fcm);
  if (!_pushCurrent(uid)) return;
  _registeredFid = fid;
  final remote = (await _notificationPrefs(uid).get()).data();
  if (!_pushCurrent(uid)) return;
  final city = prefs.getString('lucalby_${uid}_city') ?? '';
  final area = prefs.getString('lucalby_${uid}_area') ?? '';
  // Keep the existing private registration path. The discriminator tells the
  // server to send FIDs using fids, and legacy installations using tokens.
  final registration=<String,dynamic>{'uid':uid, 'token':fid, 'targetType':'fid', 'areaKey':city.isEmpty || area.isEmpty ? '' : locationKey(city,area),
    'posts':true, 'interests':true,
    'privatePreview':prefs.getBool('${prefix}privatePreview') ?? true,
    'quickReply':_quickReplyReady,
    for (final key in _pushFields.keys) key: remote?[key] is bool ? remote![key] as bool : (prefs.getBool('$prefix$key') ?? true),
  };
  final signature=jsonEncode(registration);
  if(!ask&&_lastRegistration==signature&&_lastSync!=null&&DateTime.now().difference(_lastSync!)<const Duration(minutes:5))return;
  await ref.set({...registration,'updatedAt':FieldValue.serverTimestamp()}).timeout(const Duration(seconds:25));
  _lastRegistration=signature;_lastSync=DateTime.now();
  await prefs.setBool('${prefix}enabled',true);
});
Future<void> pushSyncQuiet(String uid, {String? registeredFid}) async {
  if (!_pushCurrent(uid)) return;
  try {
    await pushSync(uid, registeredFid: registeredFid);
    if (_pushCurrent(uid)) {
      _pushRetry?.cancel();
      _pushRetryCount = 0;
    }
  } catch (error) {
    _pushLog('registration', error);
    if (!_pushCurrent(uid) || _pushRetryCount >= 3) return;
    _pushRetry?.cancel();
    final delays = [15, 45, 120];
    _pushRetry = Timer(Duration(seconds: delays[_pushRetryCount++]), () {
      unawaited(pushSyncQuiet(uid));
    });
  }
}
bool validNearbyPush(Map<String,dynamic> d){
 final id=d['noticeId'];
 return d['kind']=='nearby'&&id is String&&RegExp(r'^nearby_[a-f0-9]{64}$').hasMatch(id)&&
    d['recipientUid'] is String&&(d['recipientUid'] as String).isNotEmpty&&_alertPostPath(d)!=null&&
    (d['zone']=='1'||d['zone']=='3');
}
void openReplyPush(RemoteMessage m,String uid){
  final d=m.data, path=d['questionPath'], answerId=d['answerId'];
  if(d['recipientUid']!=uid||!_pushCurrent(uid)||path is! String||_alertPostPath(d)==null)return;
  final nearby=validNearbyPush(d);
  if(d['kind']=='nearby'&&!nearby)return;
  if(!nearby&&(answerId is! String||answerId.isEmpty||answerId.contains('/')))return;
  WidgetsBinding.instance.addPostFrameCallback((_){
    final user=FirebaseAuth.instance.currentUser;
    if(user?.uid!=uid||!_pushCurrent(uid))return;
    final shell = _activeLocalbyShell;
    if (shell == null || !shell.mounted || shell.widget.user.uid != uid) return;
    if(nearby){
      shell._navigator.currentState?.push<void>(MaterialPageRoute(builder:(_)=>NearbyPostPage(user:user!,ref:communityDb.doc(path))));
      unawaited(_dismissPushNotice(uid,d['noticeId'] as String));return;
    }
    if(d['planMember']!=null){
      if(!_planData(d))return;
      final q=communityDb.doc(path);
      final request=q.collection('activity_interest').doc(d['planMember'] as String);
      shell._navigator.currentState?.push<void>(MaterialPageRoute(builder:(_)=>ActivityChatPage(
        question:q,request:request,user:user!)));
      unawaited(_dismissPushNotice(uid,d['noticeId'] as String));
      return;
    }
    shell._navigator.currentState?.push<void>(MaterialPageRoute(builder:(_)=>AnswersPage(question:communityDb.doc(path),user:user!,focusAnswer:answerId as String)));
    final replyId = d['replyId'];
    final explicit = d['noticeId'];
    bool validNoticeId(Object? value) => value is String && value.isNotEmpty && !value.contains('/');
    final noticeId = validNoticeId(explicit) ? explicit as String :
      validNoticeId(replyId) ? replyId as String :
      (m.notification?.body == 'Open Localby to view your reply.' ? null : answerId);
    if (noticeId is String) unawaited(_dismissPushNotice(uid, noticeId));
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}
Future<void> _dismissPushNotice(String uid, String noticeId) async {
  try { await noticesFor(uid).doc(noticeId).delete(); await _cancelNoticeAlert(noticeId); }
  catch (error) { _pushLog('dismiss notice', error); }
}
void pushAttach(String uid) {
  if (_pushUid != null) { pushDetach(_pushUid!); }
  _pushUid = uid;
  _signingOut = false;
  _watchBadge(uid);
  _registeredFid = null;
  WidgetsBinding.instance.addObserver(_pushLifecycle);
  _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen((m) => openReplyPush(m,uid));
  if (!_initialPushChecked) {
    _initialPushChecked = true;
    unawaited(FirebaseMessaging.instance.getInitialMessage().then((m) {
      if (m != null) { openReplyPush(m,uid); }
    }).catchError((Object error) { _pushLog('initial message', error); }));
  }
  _registrationSubscription = FirebaseMessaging.instance.onRegistered.listen((fid) {
    if (_pushCurrent(uid) && !_registering && fid.isNotEmpty && fid != _registeredFid) {
      unawaited(pushSyncQuiet(uid, registeredFid: fid));
    }
  }, onError: (Object error) { _pushLog('registration event', error); });
  _messageSubscription = FirebaseMessaging.onMessage.listen((m) {
    if (!_pushCurrent(uid)) return;
    final recipient = m.data['recipientUid'];
    if (recipient != null && recipient != uid) return;
    if(validNearbyPush(m.data)||m.data['kind']=='thanks'){unawaited(_foregroundPlan(m.data,uid));return;}
    if(m.data['planMember']!=null){
      if(!_openPlans.any((chat)=>chat.mounted&&chat.widget.request.id==m.data['planMember']&&
        chat.widget.question.path==m.data['questionPath']&&ModalRoute.of(chat.context)?.isCurrent==true)){
        unawaited(_foregroundPlan(m.data,uid));
      }
      return;
    }
    if (_isOpenReplyChat(m, uid)) return;
    if (m.data['localbyQuickReply'] == '1') {
      unawaited(_showQuickReply(m));
      return;
    }
    // Keep reply notifications in the inbox without covering the chat composer.
    if ((m.data['answerId'] is String && (m.data['answerId'] as String).isNotEmpty) ||
        m.notification?.body == 'Open Localby to view your reply.') {
      return;
    }
    // Foreground alerts must not cover the conversation composer.
    // Stored inbox and background system notifications remain enabled.
  });
  unawaited(_initialNotificationRegistration(uid));
  final pending = _pendingQuickReplyTap;
  _pendingQuickReplyTap = null;
  if (pending != null) _openQuickReplyPayload(pending);
}

Future<void> _initialNotificationRegistration(String uid) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (!_pushCurrent(uid)) return;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    final allowed = settings.authorizationStatus == AuthorizationStatus.authorized || settings.authorizationStatus == AuthorizationStatus.provisional;
    const key = 'localby_os_notification_prompt_v1';
    if (!allowed && !(prefs.getBool(key) ?? false)) {
      await prefs.setBool(key, true);
      if (_pushCurrent(uid)) await pushSync(uid, ask: true);
    } else {
      await pushSyncQuiet(uid);
    }
  } catch (error) {
    _pushLog('initial permission', error);
  }
}
void pushDetach(String uid) {
  if (_pushUid != uid) return;
  _lastRegistration=null;_lastSync=null;
  _pushUid = null;
  _badgeSub?.cancel();_badgeSub=null;_badge('',0);
  _registeredFid = null;
  _pushRetry?.cancel();
  _pushRetryCount = 0;
  _registrationSubscription?.cancel();
  _messageSubscription?.cancel();
  _openedSubscription?.cancel();
  WidgetsBinding.instance.removeObserver(_pushLifecycle);
}
Future<void> pushLogout(String uid) async {
  _signingOut = true;
  _pushRetry?.cancel();
  try {
    await _serializePush(() async {
      final prefs = await SharedPreferences.getInstance();
      // Delete the registration even if its local enabled flag was never saved.
      await (await _pushRef(uid,prefs)).delete();
      await FirebaseMessaging.instance.unregister();
      if (_quickReplyReady) await _quickNotices.cancelAll();
      await prefs.setBool('${_pushPrefix(uid)}enabled',false);
      pushDetach(uid);
    });
  } catch (error) {
    _signingOut = false;
    rethrow;
  }
}
class PushSettingsPage extends StatefulWidget {
  const PushSettingsPage({super.key,required this.user});
  final User user;
  @override State<PushSettingsPage> createState()=>_PushSettingsPageState();
}
class _PushSettingsPageState extends State<PushSettingsPage>{
  bool busy=true, ready=false, permission=false, privatePreview=false;
  final values=<String,bool>{};
  String? status;
  @override void initState(){super.initState();load();}
  // Cache only confirmed preferences, not speculative switch changes.
  // The server document remains authoritative for new-post push delivery.
  Future<void> cachePreferences(Map<String,bool> saved) async {
    try {
      final prefs=await SharedPreferences.getInstance();
      for(final entry in saved.entries) {
        await prefs.setBool('${_pushPrefix(widget.user.uid)}${entry.key}',entry.value);
      }
    } catch (_) { /* A local cache failure does not undo a server save. */ }
  }
  Future<void> load() async {
    if(mounted)setState((){busy=true;ready=false;status=null;});
    try {
      final snapshot=await _notificationPrefs(widget.user.uid).get(const GetOptions(source:Source.server));
      final data=snapshot.data();
      final prefs=await SharedPreferences.getInstance();
      final settings=await FirebaseMessaging.instance.getNotificationSettings();
      final loaded=<String,bool>{for(final key in _pushFields.keys) key: data?[key] is bool ? data![key] as bool : (prefs.getBool('${_pushPrefix(widget.user.uid)}$key') ?? true)};
      await cachePreferences(loaded);
      if(!mounted)return;
      setState((){
        values.addAll(loaded);
        privatePreview=prefs.getBool('${_pushPrefix(widget.user.uid)}privatePreview')??true;
        permission=settings.authorizationStatus==AuthorizationStatus.authorized || settings.authorizationStatus==AuthorizationStatus.provisional;
        ready=true;
      });
    }catch(e){if(mounted)setState(()=>status=errorText(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> change(String key,bool next) async {
    if(busy||!ready)return;
    setState((){busy=true;status=null;});
    final updated={...values,key:next};
    try {
      final ref=_notificationPrefs(widget.user.uid);
      final saved=await FirebaseFirestore.instance.runTransaction<Map<String,bool>>((tx) async {
        final snapshot=await tx.get(ref);
        final current=snapshot.data();
        final merged=<String,bool>{for(final k in _pushFields.keys) k: k == key ? next : (current?[k] is bool ? current![k] as bool : (updated[k] ?? true))};
        tx.set(ref,{...merged,'updatedAt':FieldValue.serverTimestamp()});
        return merged;
      });
      await cachePreferences(saved);
      unawaited(pushSyncQuiet(widget.user.uid));
      if(mounted) { setState((){values.addAll(saved);status='Preferences saved.';}); }
    }catch(e){
      if(mounted) {
        setState(()=>status=e is FirebaseException && e.code=='permission-denied'
          ? 'Settings not saved. Please check your account and try again.'
          : 'Could not save: ${errorText(e)}');
      }
    }
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> changePrivatePreview(bool show)async{
    if(busy||!ready)return;
    setState(()=>busy=true);
    final prefs=await SharedPreferences.getInstance();
    final key='${_pushPrefix(widget.user.uid)}privatePreview';
    try{await prefs.setBool(key,show);await pushSync(widget.user.uid);if(mounted)setState(()=>privatePreview=show);}
    catch(e){await prefs.setBool(key,privatePreview);if(mounted)setState(()=>status=errorText(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> allow() async {
    if(busy)return;
    setState((){busy=true;status=null;});
    try {
      await pushSync(widget.user.uid,ask:true);
      final settings=await FirebaseMessaging.instance.getNotificationSettings();
      if(mounted)setState((){permission=settings.authorizationStatus==AuthorizationStatus.authorized || settings.authorizationStatus==AuthorizationStatus.provisional;status='Notification settings refreshed.';});
    }catch(e){if(mounted)setState(()=>status=errorText(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  IconData sectionIcon(String key)=>switch(key){'help'=>Icons.volunteer_activism_outlined,'services'=>Icons.handyman_outlined,'learn'=>Icons.school_outlined,'replies'=>Icons.message_outlined,_=>Icons.groups_outlined};
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(backgroundColor:brand,foregroundColor:Colors.white,title:const Text('Notification Settings')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      const Text('Notification Preferences',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:6),const Text('Choose which categories and message alerts you receive.'),const SizedBox(height:16),
      for(final e in _pushFields.entries) Card(color:Colors.white,child:SwitchListTile(secondary:Icon(sectionIcon(e.key),color:brand),value:values[e.key]??true,onChanged:busy||!ready?null:(v)=>change(e.key,v),title:Text(e.value,style:const TextStyle(fontWeight:FontWeight.w600)))),
      SwitchListTile(value:privatePreview,onChanged:busy||!ready?null:changePrivatePreview,title:const Text('Show message previews'),subtitle:const Text('Show sender and message text in phone notifications. Turn off for more privacy.')),
      const SizedBox(height:12),
      Container(
        padding:const EdgeInsets.all(12),
        decoration:BoxDecoration(color:const Color(0xFFFFF3DB),borderRadius:BorderRadius.circular(12)),
        child:const Row(children:[Icon(Icons.info_outline,color:brand,size:18),SizedBox(width:8),Expanded(child:Text('Turning off a category stops its push alerts, not its posts or conversations.',style:TextStyle(color:brand,fontSize:12)))]),
      ),
      const SizedBox(height:10),
      if(ready && !permission) OutlinedButton.icon(
        onPressed:busy?null:allow,
        icon:Icon(permission?Icons.refresh:Icons.notifications_active_outlined,size:19),
        label:Text(permission?'Refresh Notification Settings':'Enable phone notifications in Android',textAlign:TextAlign.center),
        style:OutlinedButton.styleFrom(foregroundColor:brand,side:const BorderSide(color:gold),minimumSize:const Size.fromHeight(48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
      ),
      if(ready&&permission) const Padding(padding:EdgeInsets.only(top:4),child:Text('Phone notifications enabled.',textAlign:TextAlign.center,style:TextStyle(fontSize:12))),
      if(!ready&&!busy) OutlinedButton(onPressed:load,child:const Text('Retry')),
      if(busy)const LinearProgressIndicator(),
      if(status!=null)Padding(padding:const EdgeInsets.all(12),child:Text(status!)),
    ]));
}

// One listener per signed-in shell, retained while the keyboard hides navigation.
final _badgeState=ValueNotifier<(String,int)>(('',0));
StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? _badgeSub;
Future<void> _badgeQueue=Future.value();
void _badge(String uid,int count,{bool force=false}){
  if(!force&&_badgeState.value==(uid,count))return;
  _badgeState.value=(uid,count);
  if(kIsWeb||defaultTargetPlatform!=TargetPlatform.android)return;
  _badgeQueue=_badgeQueue.then((_)async{
    if(_badgeState.value!=(uid,count))return;
    try{await AppBadgePlus.updateBadge(count);}catch(e){_pushLog('launcher badge',e);}
  });
}
void _watchBadge(String uid){
  _badgeSub?.cancel();
  // Wait for the first authoritative snapshot before clearing the launcher.
  _badgeSub=noticesFor(uid).where('read',isEqualTo:false).limit(50).snapshots(includeMetadataChanges:true).listen((snapshot){
    if(!_pushCurrent(uid))return;
    if(snapshot.metadata.isFromCache && snapshot.docs.isEmpty)return;
    _badge(uid,snapshot.docs.length,force:snapshot.docChanges.isNotEmpty);
    for(final change in snapshot.docChanges){
      if(change.type==DocumentChangeType.removed && snapshot.docs.length<50){
        unawaited(_cancelNoticeAlert(change.doc.id));
        final data=change.doc.data();
        if(_quickReplyReady && data!=null && data['answerId'] is String && data['questionPath'] is String){
          final id=_quickId({...data,'recipientUid':uid});
          unawaited(_quickNotices.cancel(id:id).catchError((Object e)=>_pushLog('cancel read message',e)));
        }
      }
    }
  },onError:(Object e)=>_pushLog('badge watch',e));
}
Future<void> _cancelNoticeAlert(String id)async{
  if(!_quickReplyReady)return;
  try{
    await _quickNotices.cancel(id:0,tag:id);
    await _quickNotices.cancel(id:_quickId({'answerId':id}));
  }catch(e){_pushLog('notification cancel',e);}
}
bool _planData(Map<String,dynamic> d){
  bool id(Object? v)=>v is String&&v.isNotEmpty&&!v.contains('/');
  if(d['kind']=='thanks')return _alertPostPath(d)!=null&&id(d['answerId'])&&id(d['recipientUid'])&&id(d['noticeId'])&&(d['noticeId'] as String).startsWith('thanks_')&&(d['planMember']==null||id(d['planMember']));
  return _alertPostPath(d)!=null&&id(d['planMember'])&&id(d['answerId'])&&
    id(d['recipientUid'])&&id(d['noticeId'])&&(d['noticeId'] as String).startsWith('plan_');
}
Future<void> _foregroundPlan(Map<String,dynamic> d,String uid)async{
  if(!_quickReplyReady||(!validNearbyPush(d)&&!_planData(d))||!_pushCurrent(uid))return;
  try{
    final id=d['noticeId'] as String;
    final notice=await noticesFor(uid).doc(id).get(const GetOptions(source:Source.server));
    if(!notice.exists||notice.data()?['read']==true||!_pushCurrent(uid))return;
    await _quickNotices.show(id:_quickId({'answerId':id}),payload:jsonEncode(d),
      title:validNearbyPush(d)?'New post on Localby':d['kind']=='thanks'?'You received a Thank You!':'New message on Localby',body:validNearbyPush(d)?(d['zone']=='1'?'My Area · Within 0.5 km':'Nearby · Within 1.5 km'):d['kind']=='thanks'?'You earned 10 Helping Points.':'Open your plan conversation.',
      notificationDetails:localnot.NotificationDetails(android:localnot.AndroidNotificationDetails(
        _quickChannel,'Messages',icon:'localby_notification_icon',visibility:localnot.NotificationVisibility.private,
        channelShowBadge:true,number:_noticeNumber(d,uid),onlyAlertOnce:true)));
    _refreshLauncher(uid);
  }catch(e){_pushLog('plan foreground',e);}
}
