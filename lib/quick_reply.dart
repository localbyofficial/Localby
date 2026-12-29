part of 'main.dart';

// Android data-message path, negotiated per installation. Older clients retain FCM notifications.
final _quickNotices = localnot.FlutterLocalNotificationsPlugin();
bool _quickReplyReady = false;
String? _pendingQuickReplyTap;
const _quickAction = 'localby_quick_reply';
const _quickChannel = 'localby_messages_v1';

Future<void> _initializeQuickReply() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    FirebaseMessaging.onBackgroundMessage(_quickMessageBackground);
    _quickReplyReady = await _quickNotices.initialize(
      settings: const localnot.InitializationSettings(android: localnot.AndroidInitializationSettings('localby_notification_icon')),
      onDidReceiveNotificationResponse: _handleQuickResponse,
      onDidReceiveBackgroundNotificationResponse: _quickReplyBackground,
    ) ?? false;
    final launch = await _quickNotices.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _pendingQuickReplyTap = launch?.notificationResponse?.payload;
    }
  } catch (error) {
    _quickReplyReady = false;
    _pushLog('quick reply init', error);
  }
}

Future<void> _quickFirebase() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
}

@pragma('vm:entry-point')
Future<void> _quickMessageBackground(RemoteMessage message) async {
  if (message.data['localbyQuickReply'] != '1') return;
  try {
    await _quickFirebase();
    await _showQuickReply(message);
  } catch (error) { _pushLog('background notice', error); }
}

@pragma('vm:entry-point')
void _quickReplyBackground(localnot.NotificationResponse response) async {
  try {
    await _quickFirebase();
    await _sendQuickReply(response);
  } catch (error) { _pushLog('background reply', error); }
}

Map<String, dynamic>? _quickPayload(String? raw) {
  if (raw == null) return null;
  try {
    final d = jsonDecode(raw);
    if (d is! Map<String, dynamic>) return null;
    if(d['kind']=='nearby')return validNearbyPush(d)?d:null;
    final path = d['questionPath'], uid = d['recipientUid'], answer = d['answerId'], reply = d['replyId'];
    if (path is! String || !RegExp(r'^lucalby_areas/[^/]+/questions/[^/]+$').hasMatch(path) ||
        uid is! String || uid.isEmpty || uid.contains('/') ||
        answer is! String || answer.isEmpty || answer.contains('/') ||
        (reply != null && (reply is! String || reply.isEmpty || reply.contains('/')))) {
      return null;
    }
    return d;
  } catch (_) { return null; }
}

Future<User?> _quickUser(Map<String, dynamic> d) async {
  final user = await FirebaseAuth.instance.authStateChanges().first.timeout(const Duration(seconds: 10));
  return user != null && user.emailVerified && user.uid == d['recipientUid'] ? user : null;
}

int _quickId(Map<String, dynamic> d) {
  // Stable across isolates; IDs are scoped to this notification only.
  var hash = 0;
  final key = '${d['recipientUid']}/${d['questionPath']}/${d['answerId']}/${d['replyId'] ?? ''}';
  for (final unit in key.codeUnits) { hash = ((hash * 31) + unit) & 0x7fffffff; }
  return hash;
}

int _noticeNumber(Map<String,dynamic> data,String uid) {
  final supplied=int.tryParse('${data['badge']}');
  if(supplied!=null && supplied>0)return supplied;
  final state=_badgeState.value;
  return state.$1==uid && state.$2>0 ? state.$2 : 1;
}

void _refreshLauncher(String uid) {
  final state=_badgeState.value;
  if(_pushCurrent(uid) && state.$1==uid && state.$2>0)_badge(uid,state.$2,force:true);
}

Future<void> _backgroundBadge(String uid,int? count) async {
  try {
    count ??= (await noticesFor(uid).where('read',isEqualTo:false).limit(50)
        .count().get().timeout(const Duration(seconds:5))).count;
    if(count!=null && count>=0 && FirebaseAuth.instance.currentUser?.uid==uid){
      await AppBadgePlus.updateBadge(count);
    }
  }catch(e){_pushLog('background badge',e);}
}

Future<void> _showQuickReply(RemoteMessage m) async {
  if (m.data['localbyQuickReply'] != '1') return;
  final payload = jsonEncode(<String, dynamic>{'recipientUid':m.data['recipientUid'], 'questionPath':m.data['questionPath'], 'answerId':m.data['answerId'], if(m.data['replyId'] != null) 'replyId':m.data['replyId']});
  final d = _quickPayload(payload);
  if (d == null) return;
  final user = await _quickUser(d);
  if (user == null) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final prefix = _pushPrefix(user.uid);
  if (prefs.getBool('${prefix}replies') == false) return;
  final visible = m.data['previewVisible'] == '1' && (prefs.getBool('${prefix}privatePreview') ?? true);
  if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
  final title = visible ? (m.data['noticeTitle']?.toString() ?? 'New message') : 'New message on Localby';
  final body = visible ? (m.data['noticeBody']?.toString() ?? 'Open Localby to read your message.') : 'Open Localby to read your message.';
  await _quickNotices.show(id:_quickId(d), title:title, body:body, payload:payload,
    notificationDetails: localnot.NotificationDetails(android:localnot.AndroidNotificationDetails(
      _quickChannel,'Messages',icon:'localby_notification_icon',importance:localnot.Importance.defaultImportance,
      channelShowBadge:true,number:_noticeNumber(m.data,user.uid),
      priority:localnot.Priority.defaultPriority,largeIcon:const localnot.DrawableResourceAndroidBitmap('localby_notification_large'),color:const Color(0xFF101E39),visibility:localnot.NotificationVisibility.private,
      styleInformation:localnot.BigTextStyleInformation(body),
      actions:visible ? const [localnot.AndroidNotificationAction(_quickAction,'Reply',
        inputs:[localnot.AndroidNotificationActionInput(label:'Type a reply')],
        showsUserInterface:false,cancelNotification:false,semanticAction:localnot.SemanticAction.reply),localnot.AndroidNotificationAction('localby_open','Open',showsUserInterface:true,cancelNotification:false)] : const [localnot.AndroidNotificationAction('localby_open','Open',showsUserInterface:true,cancelNotification:false)],
    )));
  if(_pushCurrent(user.uid)){
    _refreshLauncher(user.uid);
  }else{
    await _backgroundBadge(user.uid,int.tryParse('${m.data['badge']}'));
  }
}

void _handleQuickResponse(localnot.NotificationResponse response) {
  if (response.actionId == _quickAction) {
    unawaited(_sendQuickReply(response));
  } else { _openQuickReplyPayload(response.payload); }
}
void _openQuickReplyPayload(String? raw) {
  final d = _quickPayload(raw);
  if (d == null) return;
  final uid = _pushUid;
  if (uid == null || _activeLocalbyShell == null) {
    _pendingQuickReplyTap = raw;
    return;
  }
  if (d['recipientUid'] != uid) return;
  openReplyPush(RemoteMessage(data:d),uid);
}

Future<void> _sendQuickReply(localnot.NotificationResponse response) async {
  if (response.actionId != _quickAction) return;
  final d = _quickPayload(response.payload);
  if (d == null||d['kind']=='thanks'||d['planMember']!=null) return;
  final user = await _quickUser(d);
  if (user == null) return;
  final text = (response.input ?? '').trim();
  final db = FirebaseFirestore.instance;
  final q = db.doc(d['questionPath'] as String);
  final a = q.collection('answers').doc(d['answerId'] as String);
  final incoming = d['replyId'] == null ? a : a.collection('private_replies').doc(d['replyId'] as String);
  final id = response.id ?? _quickId(d);
  try {
    if (text.isEmpty || text.length > 500 || containsAbuse(text)) {
      throw StateError('Invalid reply');
    }
    await _checkLocalbyText(text);
    // All server-authorized reads; never trust FCM to establish membership.
    final results = await Future.wait([q.get(const GetOptions(source:Source.server)),a.get(const GetOptions(source:Source.server)),incoming.get(const GetOptions(source:Source.server))]);
    final post = results[0].data(), root = results[1].data(), source = results[2].data();
    if (post == null || root == null || source == null || source['unsent']==true || post['status'] != 'approved' || isActivity(post['category'])) throw StateError('Conversation unavailable');
    final owner = post['uid'], responder = root['uid'];
    if (owner is! String || responder is! String || owner == responder || !{owner,responder}.contains(user.uid)) throw StateError('Not a participant');
    final recipient = owner == user.uid ? responder : owner;
    if (source['uid'] != recipient || FirebaseAuth.instance.currentUser?.uid != user.uid) throw StateError('Invalid recipient');
    final author = await currentAuthor(user);
    // One inline response per incoming notification prevents duplicate sends on retries.
    final ref = a.collection('private_replies').doc('quick_${incoming.id}');
    final notice = noticesFor(recipient).doc(ref.id);
    final prior = await ref.get(const GetOptions(source:Source.server));
    if (prior.exists) {
      if (prior.data()?['uid'] != user.uid || prior.data()?['text'] != text) throw StateError('Already replied');
    } else {
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) throw StateError('Account changed');
      final gate=_requestState(root);
      if(gate=='declined'||(gate=='pending' && user.uid!=owner))throw StateError('Request closed');
      final batch = db.batch();
      if(gate=='pending')batch.update(a,{'requestState':'accepted'});
      batch.set(ref,{'uid':user.uid,'author':author,'text':text,'createdAt':FieldValue.serverTimestamp()});
      batch.set(notice,{'senderUid':user.uid,'questionPath':q.path,'areaId':q.parent.parent!.id,'questionId':q.id,'answerId':a.id,'replyId':ref.id,'createdAt':FieldValue.serverTimestamp(),'read':false});
      await batch.commit().timeout(const Duration(seconds:20));
    }
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
    try { await noticesFor(user.uid).doc(incoming.id).delete(); } catch (_) { /* Existing chat remains available. */ }
    await _quickNotices.cancel(id:id);
    if(_pushUid==null)await _backgroundBadge(user.uid,null);
  } catch (error) {
    _pushLog('quick reply send',error);
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
    // Commit timeout can be ambiguous: never claim failure means the server did not receive it.
    await _quickNotices.show(id:id,title:'Check your reply',body:error is _SafetyError ? error.message : 'Open Localby to confirm whether your reply was sent.',payload:response.payload,
      notificationDetails:const localnot.NotificationDetails(android:localnot.AndroidNotificationDetails(_quickChannel,'Messages',icon:'localby_notification_icon',visibility:localnot.NotificationVisibility.private)));
  }
}
