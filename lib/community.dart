part of 'main.dart';

// Keep legacy stored values readable; new selections omit Other.
const genderOptions = ['Male', 'Female', 'Other', 'Prefer not to say'];
const selectableGenderOptions = ['Male', 'Female', 'Prefer not to say'];
final communityDb = FirebaseFirestore.instance;
DocumentReference<Map<String,dynamic>> publicMember(String uid) => communityDb.collection('localby_public_members').doc(uid);
DocumentReference<Map<String,dynamic>> genderDocument(String uid) => communityDb.collection('localby_private_gender').doc(uid);
CollectionReference<Map<String,dynamic>> blocksFor(String uid) => communityDb.collection('localby_blocks').doc(uid).collection('blocked');
// Resolve identity at tap time, before any public profile reads.
bool _localbyOwnProfile(String viewerUid, String memberUid, String? sessionUid) =>
    viewerUid.isNotEmpty && sessionUid == viewerUid && memberUid == viewerUid;

void _openLocalbyProfileTab(BuildContext context, User viewer) {
  final shell = context.findAncestorStateOfType<_LocalbyShellState>() ?? _activeLocalbyShell;
  if (FirebaseAuth.instance.currentUser?.uid != viewer.uid) return;
  if (shell != null && shell.mounted && shell.widget.user.uid == viewer.uid &&
      shell._feed.currentState?.mounted == true && shell._navigator.currentState != null) {
    shell._selectTab(4);
    return;
  }
  final feed = context.findAncestorStateOfType<_FeedPageState>();
  if (feed != null && feed.mounted && feed.widget.user.uid == viewer.uid) {
    feed.profile();
  }
}

void communityOpen(BuildContext context, Widget page) {
  if (page is PublicMemberPage) {
    final sessionUid = FirebaseAuth.instance.currentUser?.uid;
    if (page.user.uid != sessionUid) return;
    if (_localbyOwnProfile(page.user.uid, page.uid, sessionUid)) {
      _openLocalbyProfileTab(context, page.user);
      return;
    }
  }
  Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));
}

class GenderLabel extends StatelessWidget {
  const GenderLabel(this.gender, {super.key});
  final Object? gender;
  @override Widget build(BuildContext context) {
    if (!genderOptions.take(3).contains(gender)) return const SizedBox.shrink();
    return Text('${gender == 'Male' ? '♂' : gender == 'Female' ? '♀' : '•'} $gender', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: gender == 'Female' ? Colors.pink.shade700 : brand));
  }
}

Future<void> reportContent(BuildContext context, User user, String path) async {
  final reason = await showModalBottomSheet<String>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
    const ListTile(title: Text('Report content', style: TextStyle(fontWeight: FontWeight.bold))),
    for (final r in ['Abusive language','Harassment or threats','Spam or scam','Private information','Other']) ListTile(leading: const Icon(Icons.flag_outlined), title: Text(r), onTap: () => Navigator.pop(ctx,r)),
  ])));
  if (reason == null || !context.mounted) return;
  try { await communityDb.collection('localby_reports').add({'uid':user.uid,'target':path,'reason':reason,'createdAt':FieldValue.serverTimestamp()}); if(context.mounted) message(context,'Report sent to the Localby Support Team.'); }
  catch(e) { if(context.mounted) message(context,errorText(e)); }
}
Future<void> toggleBlock(BuildContext context, User user, String uid, bool blocked) async {
  if (uid == user.uid) return;
  if (!blocked) {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Block member?'),
      content:const Text('You will no longer be able to message each other.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Block'))]));
    if(ok!=true||!context.mounted)return;
  }
  if (blocked) {
    final ok = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Unblock member?'),content:const Text('This member may interact with you again.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Unblock'))]));
    if(ok!=true || !context.mounted)return;
  }
  try { final ref=blocksFor(user.uid).doc(uid); if(blocked) {await ref.delete();} else {await ref.set({'createdAt':FieldValue.serverTimestamp()});} if(context.mounted) message(context,blocked?'Member unblocked.':'Member blocked.'); }
  catch(e) {if(context.mounted) message(context,errorText(e));}
}

class DiscoveryPrivacyPage extends StatelessWidget {
  const DiscoveryPrivacyPage({super.key, required this.user, required this.area});
  final User user; final Area? area;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Privacy & Discovery')),body:const Center(child:Padding(padding:EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.shield_outlined,color:brand,size:44),SizedBox(height:16),Text('Privacy settings coming soon',style:TextStyle(color:brand,fontWeight:FontWeight.bold)),SizedBox(height:8),Text('Your existing sharing preferences are preserved. Your exact location and email remain private.',textAlign:TextAlign.center)]))));
}

class BlockedMembersPage extends StatefulWidget {
 const BlockedMembersPage({super.key,required this.user});final User user;
 @override State<BlockedMembersPage> createState()=>_BlockList();
}
class _BlockList extends State<BlockedMembersPage>{
 late final blocked=blocksFor(widget.user.uid).orderBy('createdAt',descending:true).limit(100).snapshots();
 String search='';
 Widget member(String uid)=>FutureBuilder<_SharedAuthor?>(future:_sharedAuthors.lookup(widget.user.uid,uid),builder:(context,s){
 final name=s.data?.name??'Member …${uid.substring(math.max(0,uid.length-5))}';
 if(search.isNotEmpty&&!name.toLowerCase().contains(search))return const SizedBox.shrink();
 return ListTile(leading:LocalAvatar(index:s.data?.avatar??0,radius:20),title:Text(name),trailing:OutlinedButton(onPressed:()=>toggleBlock(context,widget.user,uid,true),child:const Text('Unblock')));
 });
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Blocked Users')),body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:blocked,builder:(context,s){
 if(s.hasError)return Center(child:Text(errorText(s.error!)));
 if(!s.hasData)return const Center(child:CircularProgressIndicator());
 final ids=s.data!.docs.map((e)=>e.id).toSet();
 return ListView(padding:const EdgeInsets.all(14),children:[
 if(ids.isNotEmpty)TextField(onChanged:(q)=>setState(()=>search=q.trim().toLowerCase()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search blocked users')),
 const SizedBox(height:18),const Text('Blocked',style:TextStyle(color:brand,fontWeight:FontWeight.bold,fontSize:18)),
 if(ids.isEmpty)const Text('No blocked members.'),
 for(final uid in ids)member(uid),
 ]);
 }));
}
class NearbyPeoplePage extends StatefulWidget {
  const NearbyPeoplePage({super.key,required this.user,required this.area});final User user;final Area area;
  @override State<NearbyPeoplePage> createState()=>_NearbyPeoplePageState();
}
class _NearbyPeoplePageState extends State<NearbyPeoplePage> {
  final Map<String,Future<geo.Location?>> centers={};
  Future<geo.Location?> center(String area,String city)=>centers.putIfAbsent(locationKey(city,area),()async{try{final result=await geo.Geocoding().locationFromAddress('$area, $city, India').timeout(const Duration(seconds:12));return result.isEmpty?null:result.first;}catch(_){return null;}});
  Future<double?> distance(String area)async{if(areaKey(area)==areaKey(widget.area.name))return 0;final origin=await center(widget.area.name,widget.area.city);final other=await center(area,widget.area.city);if(origin==null||other==null)return null;return Geolocator.distanceBetween(origin.latitude,origin.longitude,other.latitude,other.longitude);}
  final Map<String,Future<double?>> distances={};
  Widget member(QueryDocumentSnapshot<Map<String,dynamic>> d,String label)=>Card(child:ListTile(leading:LocalAvatar(index:avatarIndex(d.data()['avatar']),radius:22),title:Text('${d.data()['name']}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[GenderLabel(d.data()['gender']),Text(label)]),trailing:FilledButton.tonal(onPressed:()=>communityOpen(context,PublicMemberPage(user:widget.user,uid:d.id)),child:const Text('Connect')),onTap:()=>communityOpen(context,PublicMemberPage(user:widget.user,uid:d.id))));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Nearby People')),body:Column(children:[
    ListTile(leading:const Icon(Icons.shield_outlined,color:brand),title:Text(widget.area.city),subtitle:const Text('Approx. 5 km from your saved area center. Only opt-in members; never exact distances.'),trailing:IconButton(icon:const Icon(Icons.settings_outlined),onPressed:()=>communityOpen(context,DiscoveryPrivacyPage(user:widget.user,area:widget.area)))),
    Expanded(child:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:blocksFor(widget.user.uid).limit(100).snapshots(),builder:(context,b){if(b.hasError)return Center(child:Text(errorText(b.error!)));if(!b.hasData)return const Center(child:CircularProgressIndicator());final blocked=b.data!.docs.map((d)=>d.id).toSet();return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:communityDb.collection('localby_public_members').where('discoverable',isEqualTo:true).where('city',isEqualTo:cityKey(widget.area.city)).limit(100).snapshots(),builder:(context,s){if(s.hasError)return Center(child:Text(errorText(s.error!)));if(!s.hasData)return const Center(child:CircularProgressIndicator());final docs=s.data!.docs.where((d)=>d.id!=widget.user.uid&&!blocked.contains(d.id)).toList();if(docs.isEmpty)return const Center(child:Text('No visible members yet.'));return FutureBuilder<List<double?>>(future:Future.wait([for(final d in docs)distances.putIfAbsent('${d.data()['area']}',()=>distance('${d.data()['area']}'))]),builder:(context,ds){if(!ds.hasData)return const Center(child:CircularProgressIndicator());final rows=<Widget>[];for(var i=0;i<docs.length;i++){final km=ds.data![i];if(km==null||km>5000)continue;rows.add(member(docs[i],km==0?'Same neighborhood':km<=1000?'Area center within about 1 km':km<=3000?'Area center within about 3 km':'Area center within about 5 km'));}if(rows.isEmpty)return const Center(child:Text('No visible members in known nearby areas.'));return ListView(padding:const EdgeInsets.all(12),children:rows);});});})),
  ]));
}

bool memberProfileVisible(Map<String,dynamic>? d) =>
    d != null && (d.containsKey('profileVisible') ? d['profileVisible'] : d['discoverable']) == true;

bool memberPublicPost(Map<String,dynamic> d,String uid) =>
    d['uid']==uid && d['status']=='approved' && activePost(d) &&
    d['private']!=true && (d['visibility']==null || d['visibility']=='public');

class PublicMemberPage extends StatefulWidget {
  const PublicMemberPage({super.key,required this.user,required this.uid,this.sourcePost});
  final DocumentReference<Map<String,dynamic>>? sourcePost;
  final User user;
  final String uid;
  @override State<PublicMemberPage> createState()=>_MemberState();
}
class _MemberWait extends StatefulWidget {
  const _MemberWait({super.key, required this.retry});
  final VoidCallback retry;
  @override State<_MemberWait> createState()=>_MemberWaitState();
}
class _MemberWaitState extends State<_MemberWait> {
  Timer? timer;
  bool slow=false;
  @override void initState(){
    super.initState();
    timer=Timer(const Duration(seconds:8),(){
      if(mounted)setState(()=>slow=true);
    });
  }
  @override void dispose(){
    timer?.cancel();
    super.dispose();
  }
  @override Widget build(BuildContext context)=>Center(
    child:Column(mainAxisSize:MainAxisSize.min,children:[
      const SizedBox.square(dimension:26,child:CircularProgressIndicator(
        color:brand,strokeWidth:2.5,semanticsLabel:'Loading profile')),
      if(slow)...[
        const SizedBox(height:14),
        const Text('Still connecting…'),
        TextButton(onPressed:widget.retry,child:const Text('Retry')),
      ],
    ]),
  );
}
class _MemberState extends State<PublicMemberPage>{
  int attempt=0;
  void _retryMember() =>setState((){
        attempt++;
        block=blocksFor(widget.user.uid).doc(widget.uid).snapshots(includeMetadataChanges:true);
        profile=_watchProfile();
        identity=_displayNameRef(widget.uid).snapshots();
        rewards=_rewardRef(widget.uid).snapshots(includeMetadataChanges:true);
        posts=postStream();
        _memberDate=null;
      });
  Widget _waitingMember()=>_MemberWait(key:ValueKey(attempt),retry:_retryMember);

  late var identity=_displayNameRef(widget.uid).snapshots();
  late var block=blocksFor(widget.user.uid).doc(widget.uid).snapshots(includeMetadataChanges:true);
  late var profile=_watchProfile();
  Stream<DocumentSnapshot<Map<String,dynamic>>> _watchProfile() async* {
    final member=publicMember(widget.uid);
    final viewer=widget.user.uid;
    for(int pass=0;pass<2;pass++){
      try{
        await for(final snapshot in member.snapshots(includeMetadataChanges:true)){
          if(!mounted || FirebaseAuth.instance.currentUser?.uid!=viewer)return;
          yield snapshot;
        }
        return;
      }on FirebaseException catch(e){
        debugPrint('Localby profile read: ${e.code}');
        if(pass!=0 || !['permission-denied','unauthenticated','unavailable','deadline-exceeded'].contains(e.code)) rethrow;
        if(!mounted || FirebaseAuth.instance.currentUser?.uid!=viewer) return;
        if(e.code=='permission-denied'||e.code=='unauthenticated'){
          await widget.user.getIdToken(true).timeout(const Duration(seconds:10));
        }else{
          await Future<void>.delayed(const Duration(milliseconds:500));
        }
        if(!mounted || FirebaseAuth.instance.currentUser?.uid!=viewer)return;
      }
    }
  }
  Widget _readFailure(Object? error,String stage){
    final code=error is FirebaseException?error.code:error is TimeoutException?'deadline-exceeded':'unknown';
    debugPrint('Localby member $stage: $code');
    if(code=='permission-denied')return status('Profile unavailable. You don’t have access to this profile.',retry:true,locked:true);
    if(['unauthenticated','user-disabled','user-token-expired','invalid-user-token'].contains(code)){
      return status('Please sign in again to view this profile.',locked:true);
    }
    if(['unavailable','deadline-exceeded','network-request-failed'].contains(code)){
      return status('Connection interrupted. Check your internet and retry.',retry:true);
    }
    return status('Could not load member details ($stage: $code).',retry:true);
  }
  late var rewards=_rewardRef(widget.uid).snapshots(includeMetadataChanges:true);
  late var posts=postStream();
  Stream<QuerySnapshot<Map<String,dynamic>>> postStream()=>communityDb.collectionGroup('questions').where('uid',isEqualTo:widget.uid)
    .where('status',isEqualTo:'approved').orderBy('createdAt',descending:true).limit(50).snapshots(includeMetadataChanges:true);
  Widget status(String label,{bool retry=false,bool locked=false})=>Center(child:SingleChildScrollView(child:Column(
    mainAxisSize:MainAxisSize.min,children:[
      Icon(retry&&!locked?Icons.cloud_off_outlined:Icons.lock_outline,color:brand,size:36),
      Padding(padding:const EdgeInsets.all(14),child:Text(label,textAlign:TextAlign.center)),
      if(retry)TextButton(onPressed:_retryMember,child:const Text('Retry')),
      if(!retry) ...[report(),controls(false)]
    ])));
  Widget report()=>OutlinedButton.icon(onPressed:()=>reportContent(context,widget.user,'localby_public_members/${widget.uid}'),icon:const Icon(Icons.flag_outlined,size:17),label:const Text('Report'));
  Widget header(Widget photo,Widget name,String gender)=>LayoutBuilder(builder:(context,c){
    final person=Row(children:[photo,const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[name,if(gender.isNotEmpty)Text(gender)]))]);
    if(c.maxWidth<300||MediaQuery.textScalerOf(context).scale(14)>17)return Column(children:[person,Wrap(spacing:8,children:[report(),controls(false)])]);
    return Row(children:[Expanded(child:person),Column(children:[report(),controls(false)])]);
  });
  Widget controls(bool blocked)=>OutlinedButton.icon(
    style:OutlinedButton.styleFrom(foregroundColor:Colors.red.shade800,side:BorderSide(color:Colors.red.shade300)),
    onPressed:()=>toggleBlock(context,widget.user,widget.uid,blocked),
    icon:const Icon(Icons.block,size:18),label:Text(blocked?'Unblock':'Block'));
  Future<({String date,bool verified})?>? _memberDate;
  Future<({String date,bool verified})?> memberDate() async {
    try {
      final token=await widget.user.getIdToken().timeout(const Duration(seconds:10));
      if(token==null)return null;
      final project=Firebase.app().options.projectId;
      final response=await http.post(Uri.https('us-central1-$project.cloudfunctions.net','/localbyMemberSince'),headers:{'Authorization':'Bearer $token','Content-Type':'application/json'},body:jsonEncode({'data':{'uid':widget.uid}})).timeout(const Duration(seconds:15));
      if(response.statusCode!=200)return null;
      final body=jsonDecode(response.body);
      final result=body['result']??body['data'];
      final value=result?['date'];
      if(value is! String || value.isEmpty)return null;
      return (date:value,verified:result['verified']==true);
    }catch(_){return null;}
  }
  Widget detail(IconData icon,String label,String value)=>Row(children:[Icon(icon,size:17,color:Colors.black45),const SizedBox(width:10),Expanded(child:Text(label,style:const TextStyle(color:Colors.black54))),Flexible(child:Text(value,textAlign:TextAlign.end,style:const TextStyle(color:brand,fontWeight:FontWeight.w500)))]);
  Widget postRow(QueryDocumentSnapshot<Map<String,dynamic>> e){
    final d=e.data();final category='${d['category']??'Local Help'}';final color=categoryColor(category);
    return IntrinsicHeight(child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Container(width:3,decoration:BoxDecoration(color:color,borderRadius:BorderRadius.circular(3))),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Wrap(spacing: 8,runSpacing: 4,crossAxisAlignment: WrapCrossAlignment.center,children:[postTags(d), Text(replyTimeLabel(d['createdAt']),style:PostTypeStyle.meta)]),const SizedBox(height:10),Text(postBody(d),style:PostTypeStyle.body),const SizedBox(height:6),Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,children:[QuestionLikeButton(question:e.reference,user:widget.user,count:d['likeCount'] is int?d['likeCount'] as int:0),if(isActivity(category))ActivityInterestButton(question:e.reference,user:widget.user,owner:false,closed:d['planClosed']==true) else TextButton.icon(onPressed:()=>communityOpen(context,AnswersPage(question:e.reference,user:widget.user)),icon:const Icon(Icons.chevron_right,size:17),label:const Text('Message'))])]))]));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(backgroundColor:brand,foregroundColor:Colors.white,title:const Text('Member profile')),
    body:StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(key:ValueKey(attempt),stream:block,builder:(context,b){
      if(b.hasError)return _readFailure(b.error,'access');
      if(!b.hasData)return _waitingMember();
      if(b.data!.metadata.isFromCache||b.data!.metadata.hasPendingWrites)return _waitingMember();
      if(b.data!.exists)return Center(child:controls(true));
      return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:profile,builder:(context,s){
        if(s.hasError)return _readFailure(s.error,'profile');
        if(!s.hasData)return _waitingMember();
        if(s.data!.metadata.isFromCache||s.data!.metadata.hasPendingWrites)return _waitingMember();
        final data=s.data!.data();
        if(memberProfileVisible(data))return memberCard(data!);
        // Legacy accounts use the same layout, with shared identity fields only.
        return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
          stream:identity,builder:(context,author){
            if(author.hasError)return _readFailure(author.error,'identity');
            if(!author.hasData)return _waitingMember();
            return memberCard({
              ...?author.data!.data(),
              'profileCity':data?['profileCity'],
              'gender':data?['gender'],
            });
          });
      });
    }));

  Widget memberCard(Map<String,dynamic> d) {
        final name=d['name'] is String?d['name'] as String:'Member';
        final bio=d['publicBio'];
        final gender=['Male','Female','Other'].contains(d['gender'])?d['gender'] as String:'Not shared';
        return ListView(padding:const EdgeInsets.symmetric(vertical:6),children:[
          Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFFFFFEFA),borderRadius:BorderRadius.circular(16)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            header(LocalAvatar(index:avatarIndex(d['avatar']),radius:35),Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(name,style:const TextStyle(color:brand,fontSize:23,fontWeight:FontWeight.w800)),const Text('Localby member',style:TextStyle(color:Colors.black54,fontSize:12))]),''),
            const Divider(color:Color(0xFFEAE5DA)),
            StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:rewards,builder:(context,r){
              if(r.hasError)return const Text('Level unavailable');
              if(r.data?.metadata.isFromCache!=false)return const LinearProgressIndicator();
              final count=_total(r.data?.data());final level=helpingLevel(count);
              return Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFFF7EFDB),borderRadius:BorderRadius.circular(10)),child:Row(children:[if(level>0)_medal(count,size:30) else const Icon(Icons.handshake_outlined,color:brand,size:30),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Current level · Level $level',style:const TextStyle(color:Color(0xFF806849),fontSize:12)),Text(level>0?rewardBadge(count):'Localby member',style:const TextStyle(color:brand,fontWeight:FontWeight.bold,fontSize:16))]))]));
            }),
            const SizedBox(height:14),Row(crossAxisAlignment:CrossAxisAlignment.start,children:[const Icon(Icons.notes,color:Colors.black45,size:17),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Bio',style:TextStyle(color:Colors.black54,fontSize:12)),Text(bio is String&&bio.trim().isNotEmpty&&safePublicBio(bio)?bio:'Not shared',style:const TextStyle(color:brand))]))]),
            const Divider(color:Color(0xFFEEEAE0)),detail(Icons.person_outline,'Gender',gender),
            const Divider(color:Color(0xFFEEEAE0)),detail(Icons.location_city_outlined,'City',d['profileCity'] as String? ?? 'Not shared'),
            const Divider(color:Color(0xFFEEEAE0)),FutureBuilder<({String date,bool verified})?>(future:_memberDate??=memberDate(),builder:(context,date){
              if(date.connectionState==ConnectionState.done && date.data==null){
                return Row(children:[const Expanded(child:Text('Member since')),TextButton(
                  onPressed:()=>setState(()=>_memberDate=memberDate()),child:const Text('Retry'))]);
              }
              return Column(children:[
                detail(Icons.calendar_today_outlined,'Member since',date.data?.date??'Loading…'),
                if(date.data?.verified==true)const Padding(padding:EdgeInsets.only(top:10),
                  child:Row(children:[Icon(Icons.verified,size:17,color:brand),SizedBox(width:10),Text('Email verified')])),
              ]);
            }),
          ])),
          const SizedBox(height:8),
          StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:posts,builder:(context,s){
            if(s.hasError)return Center(child:TextButton(onPressed:()=>setState(()=>posts=postStream()),child:const Text('Posts unavailable · Retry')));
            if(s.data?.metadata.isFromCache!=false)return const LinearProgressIndicator();
            final visible=s.data!.docs.where((e)=>!e.metadata.hasPendingWrites&&memberPublicPost(e.data(),widget.uid)).toList();
            return Container(color:_postBackground,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Container(color:_postBackground,padding:const EdgeInsets.fromLTRB(16,14,16,0),child:Column(children:[Row(children:[Expanded(child:Text("$name's Posts",style:const TextStyle(color:brand,fontSize:18,fontWeight:FontWeight.w800))),Text('${visible.length} ${visible.length==1?'post':'posts'}',style:const TextStyle(color:Color(0xFF806849),fontWeight:FontWeight.w600))]),const SizedBox(height:10),const Divider(color:gold,height:1,thickness:1)])),
              if(visible.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('No active posts.')),
              for(int i=0;i<visible.length;i++) ...[if(i>0)const Divider(height:1,color:Color(0xFFDDE2E8)),Container(key:ValueKey(visible[i].reference.path),color:Colors.white,padding:const EdgeInsets.all(16),child:postRow(visible[i]))]
            ]));
          })
        ]);
  }
}
bool safePublicBio(String text)=>text.length<=160&&!containsAbuse(text)&&
  !RegExp(r'@|(?:\d[\s.+()-]*){7}|\d+\.\d+|\b(?:house|flat|plot|door|street|apartment)\b',caseSensitive:false).hasMatch(text);

Future<void> clearAllNotices(BuildContext context,User user) async {
 try {
  final cutoff=Timestamp.now();
  while(true){
   final docs=await noticesFor(user.uid).where('createdAt',isLessThanOrEqualTo:cutoff).limit(50).get();
   if(docs.docs.isEmpty)break;
   final batch=communityDb.batch();for(final d in docs.docs){batch.delete(d.reference);}await batch.commit();
   for(final d in docs.docs){await _cancelNoticeAlert(d.id);}
  }
  final left=await noticesFor(user.uid).where('read',isEqualTo:false).limit(50).get(const GetOptions(source:Source.server));
  if(_pushCurrent(user.uid)){
    if(left.docs.isEmpty&&_quickReplyReady){await _quickNotices.cancelAll();}
    if(_pushCurrent(user.uid))_badge(user.uid,left.docs.length,force:true);
  }
  if(context.mounted)message(context,'Notifications cleared.');
 }catch(e){if(context.mounted)message(context,errorText(e));}
}
class NoticeBar extends StatelessWidget {
  const NoticeBar({super.key, required this.filter, required this.onSelect});
  final String filter;
  final ValueChanged<String> onSelect;

  // Preserve existing filter keys so nearby notices keep their routing.
  static const options = [
    ('All', 'All', Icons.notifications_none),
    ('Nearby posts', 'New Post', Icons.location_on_outlined),
    ('Messages', 'Messages', Icons.forum_outlined),
    ('Thanks', 'Thanks', Icons.volunteer_activism_outlined),
  ];

  Widget _tab(String key, String label, IconData icon) {
    final active = filter == key;
    final ink = active ? areaSelectionGold : Colors.white;
    return Expanded(child: Semantics(
      button: true, selected: active,
      child: Ink(
        decoration: _tabGlow(active),
        child: InkWell(
          onTap: () => onSelect(key),
          borderRadius: BorderRadius.circular(32),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 9, 3, 8),
            child: Column(mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: ink, size: 21),
              const SizedBox(height: 3),
              FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1,
                  style: areaLabelStyle.copyWith(color: ink))),
              const SizedBox(height: 4),
              Container(width: 42, height: 3, decoration: BoxDecoration(
                color: active ? areaSelectionGold : Colors.transparent,
                borderRadius: BorderRadius.circular(4))),
            ]),
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => Material(
    color: brand,
    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: IntrinsicHeight(child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final (key, label, icon) in options) _tab(key, label, icon)],
      )),
    ),
  );
}
String noticeDay(Object? timestamp,{DateTime? now}){
 if(timestamp is! Timestamp)return 'Today';
 final date=timestamp.toDate().toLocal(),today=now??DateTime.now();
 if(DateUtils.isSameDay(date,today))return 'Today';
 if(DateUtils.isSameDay(date,DateTime(today.year,today.month,today.day-1)))return 'Yesterday';
 return 'Earlier';
}
class CommunityNotifications extends StatefulWidget {
  const CommunityNotifications({super.key, required this.user});
  final User user;
  @override State<CommunityNotifications> createState() => _CommunityNotificationsState();
}
class _CommunityNotificationsState extends State<CommunityNotifications> {
  String filter = 'All';
  bool clearing = false;
  Future<void> _clear() async {
    if (clearing) return;
    if (!mounted) return;
    setState(() => clearing = true);
    try { await clearAllNotices(context, widget.user); }
    finally { if (mounted) setState(() => clearing = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    backgroundColor: _postBackground,
    appBar: AppBar(backgroundColor: brand, foregroundColor: Colors.white,
      automaticallyImplyLeading: true,
      title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.w700)), actions: [
        TextButton(onPressed: clearing ? null : _clear, child: const Text('Clear All', style: TextStyle(color: gold))),
        const SizedBox(width: 8),
      ]),
    body: Column(children: [
      NoticeBar(filter:filter,onSelect:(v)=>setState(()=>filter=v)),
      if (clearing) const LinearProgressIndicator(),
      Expanded(child: AnswerNotices(user: widget.user, filter: filter)),
    ]),
  );
}

class CommunityEventsPage extends StatelessWidget {
  const CommunityEventsPage({super.key,required this.user,required this.area,required this.isMeetup});final User user;final Area area;final bool isMeetup;
  String get collection=>isMeetup?'localby_meetups':'localby_groups';
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(isMeetup?'Meetup':'Local Groups')),floatingActionButton:FloatingActionButton.extended(onPressed:()=>communityOpen(context,CommunityCreatePage(user:user,area:area,isMeetup:isMeetup)),icon:const Icon(Icons.add),label:Text(isMeetup?'Create meetup':'Create group')),body:Column(children:[ListTile(leading:Icon(isMeetup?Icons.sports_soccer:Icons.groups,color:brand),title:Text('${isMeetup?'Meetups':'Groups'} in ${area.city}'),subtitle:Text(isMeetup?'Sports, bike rides and car rides':'Find communities and join discussions.')),Expanded(child:CommunityListing(user:user,area:area,isMeetup:isMeetup))]));
}
class CommunityListing extends StatefulWidget {
  const CommunityListing({super.key,required this.user,required this.area,required this.isMeetup});final User user;final Area area;final bool isMeetup;
  @override State<CommunityListing> createState()=>_CommunityListingState();
}
class _CommunityListingState extends State<CommunityListing>{
  String filter='All';
  @override Widget build(BuildContext context){final col=widget.isMeetup?'localby_meetups':'localby_groups';final types=widget.isMeetup?['All','Sports','Rides']:['All','Community','Food','Travel','Other'];return Column(children:[SingleChildScrollView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:12),child:Row(children:[for(final type in types)Padding(padding:const EdgeInsets.only(right:6),child:ChoiceChip(label:Text(type),selected:filter==type,onSelected:(_)=>setState(()=>filter=type)))])),Expanded(child:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:communityDb.collection(col).where('city',isEqualTo:cityKey(widget.area.city)).limit(100).snapshots(),builder:(context,s){if(s.hasError)return Center(child:Text(errorText(s.error!)));if(!s.hasData)return const Center(child:CircularProgressIndicator());final docs=s.data!.docs.where((d)=>(filter=='All'||d.data()['category']==filter)&&(!widget.isMeetup||(d.data()['startsAt'] is Timestamp&&(d.data()['startsAt'] as Timestamp).toDate().isAfter(DateTime.now())))).toList(); if(widget.isMeetup){docs.sort((a,b)=>(a.data()['startsAt'] as Timestamp).millisecondsSinceEpoch.compareTo((b.data()['startsAt'] as Timestamp).millisecondsSinceEpoch));}if(docs.isEmpty)return const Center(child:Text('Nothing here yet. Create the first one!'));return ListView(padding:const EdgeInsets.fromLTRB(12,8,12,90),children:[for(final d in docs)Card(child:ListTile(leading:CircleAvatar(child:Icon(d.data()['category']=='Sports'?Icons.sports_soccer:d.data()['category']=='Rides'?Icons.directions_bike:Icons.groups_outlined)),title:Text('${d.data()['title']}'),subtitle:Text('${d.data()['category']} · ${d.data()['area']}${widget.isMeetup?'\n${dateLabel(d.data()['startsAt'])}':''}'),trailing:const Icon(Icons.chevron_right),onTap:()=>communityOpen(context,CommunityDetailPage(user:widget.user,ref:d.reference,isMeetup:widget.isMeetup))))]);}))]);}
}
class CommunityCreatePage extends StatefulWidget {
  const CommunityCreatePage({super.key,required this.user,required this.area,required this.isMeetup});final User user;final Area area;final bool isMeetup;
  @override State<CommunityCreatePage> createState()=>_CommunityCreatePageState();
}
class _CommunityCreatePageState extends State<CommunityCreatePage>{
  final title=TextEditingController(),description=TextEditingController(),venue=TextEditingController();late String type=widget.isMeetup?'Sports':'Community';DateTime? starts;bool busy=false;
  @override void dispose(){title.dispose();description.dispose();venue.dispose();super.dispose();}
  Future<void> pick()async{final now=DateTime.now();final date=await showDatePicker(context:context,firstDate:now,lastDate:now.add(const Duration(days:365)),initialDate:now);if(date==null||!mounted)return;final time=await showTimePicker(context:context,initialTime:TimeOfDay.now());if(time!=null&&mounted)setState(()=>starts=DateTime(date.year,date.month,date.day,time.hour,time.minute));}
  Future<void> save()async{final t=clean(title.text),d=clean(description.text),v=clean(venue.text);if(t.length<3||d.length<5||t.length>80||d.length>500||(widget.isMeetup&&(starts==null||!starts!.isAfter(DateTime.now())||v.length<3||v.length>100))){message(context,'Complete the required fields and choose a future time.');return;}if([t,d,v].any(containsAbuse)){message(context,'Inappropriate language detected. Please edit.');return;}setState(()=>busy=true);try{await _checkLocalbyText('$t\n$d\n$v');if(!mounted)return;final ref=communityDb.collection(widget.isMeetup?'localby_meetups':'localby_groups').doc();final batch=communityDb.batch();batch.set(ref,{'uid':widget.user.uid,'title':t,'description':d,'category':type,'city':cityKey(widget.area.city),'area':areaKey(widget.area.name),'createdAt':FieldValue.serverTimestamp(),if(widget.isMeetup)...{'venue':v,'startsAt':Timestamp.fromDate(starts!)}});batch.set(ref.collection('members').doc(widget.user.uid),{'createdAt':FieldValue.serverTimestamp()});await batch.commit();if(mounted && ModalRoute.of(context)?.isCurrent == true)Navigator.pop(context);}catch(e){if(mounted)message(context,errorText(e));}finally{if(mounted)setState(()=>busy=false);}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.isMeetup?'Create meetup':'Create group')),body:ListView(padding:const EdgeInsets.all(20),children:[Text('Area: ${widget.area.label}'),const SizedBox(height:12),TextField(controller:title,maxLength:80,decoration:const InputDecoration(labelText:'Title')),DropdownButtonFormField<String>(initialValue:type,items:[for(final t in widget.isMeetup?['Sports','Rides']:['Community','Food','Travel','Other'])DropdownMenuItem(value:t,child:Text(t))],onChanged:busy?null:(v){if(v!=null)setState(()=>type=v);},decoration:const InputDecoration(labelText:'Category')),const SizedBox(height:12),TextField(controller:description,maxLength:500,maxLines:4,decoration:const InputDecoration(labelText:'Description')),if(widget.isMeetup)...[TextField(controller:venue,maxLength:100,decoration:const InputDecoration(labelText:'Public meeting place',helperText:'Never use your home address.')),OutlinedButton.icon(onPressed:busy?null:pick,icon:const Icon(Icons.calendar_month),label:Text(starts==null?'Choose date and time':starts.toString().substring(0,16)))],FilledButton(onPressed:busy?null:save,child:Text(busy?'Creating…':'Create'))]));
}
class CommunityDetailPage extends StatelessWidget {
  const CommunityDetailPage({super.key,required this.user,required this.ref,required this.isMeetup});final User user;final DocumentReference<Map<String,dynamic>> ref;final bool isMeetup;
  Future<void> membership(BuildContext context,bool joined)async{try{final m=ref.collection('members').doc(user.uid);if(joined){await m.delete();}else{await m.set({'createdAt':FieldValue.serverTimestamp()});}}catch(e){if(context.mounted)message(context,errorText(e));}}
  Future<void> remove(BuildContext context)async{final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(isMeetup?'Cancel meetup?':'Delete group?'),content:const Text('This will remove it from the community list.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove'))]));if(yes!=true||!context.mounted)return;try{await ref.delete();if(context.mounted && ModalRoute.of(context)?.isCurrent == true)Navigator.pop(context);}catch(e){if(context.mounted)message(context,errorText(e));}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(isMeetup?'Meetup details':'Group details'),actions:[IconButton(icon:const Icon(Icons.flag_outlined),onPressed:()=>reportContent(context,user,ref.path))]),body:StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:ref.snapshots(),builder:(context,s){if(s.hasError)return Center(child:Text(errorText(s.error!)));if(!s.hasData)return const Center(child:CircularProgressIndicator());final d=s.data!.data();if(d==null)return const Center(child:Text('No longer available.'));return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:ref.collection('members').doc(user.uid).snapshots(),builder:(context,m){if(m.hasError)return Center(child:Text(errorText(m.error!)));if(!m.hasData)return const Center(child:CircularProgressIndicator());final joined=m.data!.exists;return ListView(padding:const EdgeInsets.all(20),children:[Icon(isMeetup?Icons.event:Icons.groups,size:64,color:brand),Text('${d['title']}',style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold)),Text('${d['category']} · ${d['area']}, ${d['city']}'),const SizedBox(height:12),Text('${d['description']}'),if(isMeetup)...[ListTile(leading:const Icon(Icons.calendar_month),title:Text(dateLabel(d['startsAt']))),ListTile(leading:const Icon(Icons.place_outlined),title:Text('${d['venue']}')),const Text('Meet in a public place. Follow local safety and traffic rules.')],FilledButton(onPressed:()=>membership(context,joined),child:Text(joined?'Leave':isMeetup?'Join meetup':'Join group')),if(joined&&!isMeetup)OutlinedButton(onPressed:()=>communityOpen(context,GroupDiscussionPage(user:user,ref:ref)),child:const Text('Open group discussion')),if(d['uid']==user.uid)TextButton(onPressed:()=>remove(context),child:Text(isMeetup?'Cancel meetup':'Delete group',style:const TextStyle(color:Colors.red)))]);});}));
}
class GroupDiscussionPage extends StatefulWidget{
  const GroupDiscussionPage({super.key,required this.user,required this.ref});final User user;final DocumentReference<Map<String,dynamic>> ref;
  @override State<GroupDiscussionPage> createState()=>_GroupDiscussionPageState();
}
class _GroupDiscussionPageState extends State<GroupDiscussionPage>{final text=TextEditingController();final Set<String> blocked={};StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? subscription;bool busy=false;@override void initState(){super.initState();subscription=blocksFor(widget.user.uid).limit(100).snapshots().listen((s){if(mounted)setState(()=>blocked..clear()..addAll(s.docs.map((d)=>d.id)));},onError:(Object e){if(mounted)message(context,errorText(e));});}@override void dispose(){subscription?.cancel();text.dispose();super.dispose();}Future<void> send()async{final t=clean(text.text);if(busy||t.isEmpty||t.length>500)return;if(containsAbuse(t)){message(context,'Please use respectful language.');return;}setState(()=>busy=true);try{await _checkLocalbyText(t);if(!mounted)return;await widget.ref.collection('messages').add({'uid':widget.user.uid,'author':await currentAuthor(widget.user),'text':t,'createdAt':FieldValue.serverTimestamp()});if(mounted)text.clear();}catch(e){if(mounted)message(context,errorText(e));}finally{if(mounted)setState(()=>busy=false);}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Group discussion')),body:Column(children:[Expanded(child:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:widget.ref.collection('messages').orderBy('createdAt',descending:true).limit(50).snapshots(),builder:(context,s){if(s.hasError)return Center(child:Text(errorText(s.error!)));if(!s.hasData)return const Center(child:CircularProgressIndicator());return ListView(reverse:true,children:[for(final d in s.data!.docs)if(!blocked.contains(d.data()['uid'])&&!_hiddenMessage(d.data(),widget.user.uid))ListTile(title:MemberProfileLink(viewer:widget.user,uid:d.data()['uid'],child:SyncedAuthor(viewer:widget.user,uid:d.data()['uid'],fallback:'${d.data()['author']??'Member'}',builder:(name)=>Text(name))),subtitle:Text("${d.data()['text']}${d.data()['editedAt'] is Timestamp ? ' · Edited' : ''}"),
          trailing:ReplyMenu(user:widget.user,ref:d.reference,data:d.data()))]);})),SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[Expanded(child:TextField(controller:text,maxLength:500,decoration:const InputDecoration(hintText:'Write a message',counterText:''))),IconButton(onPressed:busy?null:send,icon:const Icon(Icons.send,color:brand))])))]));}

class QuestionLikeButton extends StatefulWidget {
  const QuestionLikeButton({super.key,required this.question,required this.user,required this.count});
  final DocumentReference<Map<String,dynamic>> question;final User user;final int count;
  @override State<QuestionLikeButton> createState()=>_QuestionLikeButtonState();
}
class _QuestionLikeButtonState extends State<QuestionLikeButton>{
  late final like=widget.question.collection('localby_likes').doc(widget.user.uid);
  late final stream=like.snapshots();bool busy=false;
  Future<void> toggle()async{if(busy)return;setState(()=>busy=true);try{await communityDb.runTransaction<void>((tx)async{final q=await tx.get(widget.question);final l=await tx.get(like);final data=q.data();if(data==null||data['status']!='approved')throw Exception('This post is not available.');final count=data['likeCount'] is int?data['likeCount'] as int:0;if(l.exists){if(count<1)throw Exception('Like count needs an admin review.');tx.delete(like);tx.update(widget.question,{'likeCount':count-1});}else{tx.set(like,{'createdAt':FieldValue.serverTimestamp()});tx.update(widget.question,{'likeCount':count+1});}});}catch(e){if(mounted)message(context,errorText(e));}finally{if(mounted)setState(()=>busy=false);}}
  @override Widget build(BuildContext context)=>StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:stream,builder:(context,s){final liked=s.data?.exists??false;return TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      padding: EdgeInsets.zero,
    ),
    onPressed: busy || !s.hasData || s.hasError ? null : toggle,
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(liked ? Icons.favorite : Icons.favorite_border,
        size: 20, color: liked ? PostTypeStyle.gold : PostTypeStyle.navy),
      const SizedBox(width: 7),
      Text(widget.count.toString(), style: PostTypeStyle.action),
    ]),
  );});
}

CollectionReference<Map<String,dynamic>> noticesFor(String uid)=>communityDb.collection('localby_notifications').doc(uid).collection('items');
// One inbox and one notice ID for All and category-specific views. Category is
// resolved from the existing parent post; no duplicate notices or rules changes.
String? _alertPostPath(Map<String,dynamic> data) {
  final path = data['questionPath'];
  return path is String && RegExp(r'^lucalby_areas/[^/]+/questions/[^/]+$').hasMatch(path) ? path : null;
}
// Use the same post + peer identity as the conversation screen. The fallback
// keeps malformed legacy notices separate instead of combining unrelated chats.
String alertConversationKey(Map<String,dynamic> data, String noticeId) {
  final path = _alertPostPath(data);
  final sender = data['senderUid'];
  if (path == null || sender is! String || sender.isEmpty || sender.contains('/')) {
    return jsonEncode(['notice', noticeId]);
  }
  if(data['kind']=='nearby')return jsonEncode(['nearby',noticeId]);
  if(['interest_request','interest_cancel'].contains(data['kind']))return jsonEncode(['interest',noticeId]);
  if(data['kind']=='thanks')return jsonEncode(['thanks',noticeId]);
  return jsonEncode(['conversation', path, sender]);
}

// Pure helper so grouping, unread counts and ordering can be unit tested.
List<List<T>> groupUnreadAlerts<T>(Iterable<T> items,
    Map<String,dynamic> Function(T) dataOf, String Function(T) idOf) {
  final sorted = items.where((item) => dataOf(item)['read'] != true).toList()
    ..sort((a,b) {
      final time = _seenTime(dataOf(b)['createdAt']).compareTo(_seenTime(dataOf(a)['createdAt']));
      return time != 0 ? time : idOf(b).compareTo(idOf(a));
    });
  final groups = <String,List<T>>{};
  for (final item in sorted) {
    final key = alertConversationKey(dataOf(item), idOf(item));
    groups.putIfAbsent(key, () => <T>[]).add(item);
  }
  return groups.values.toList();
}

class AnswerNotices extends StatefulWidget {
  const AnswerNotices({super.key, required this.user, this.filter = 'All'});
  final User user;
  final String filter;
  @override State<AnswerNotices> createState() => _AnswerNoticesState();
}
class _AnswerNoticesState extends State<AnswerNotices> {
  late final _stream = noticesFor(widget.user.uid).where('read', isEqualTo: false).limit(50).snapshots();
  QuerySnapshot<Map<String,dynamic>>? _lastSnapshot;
  Future<Map<String,Object?>>? _categories;
  final _categoryCache=<String,Object?>{};
  final _summaries=<String,String>{};
  Future<Map<String,Object?>> _loadCategories(List<QueryDocumentSnapshot<Map<String,dynamic>>> docs) async {
    final known={for(final doc in docs)if(doc.data()['planMember']!=null&&_alertPostPath(doc.data())!=null)_alertPostPath(doc.data())!:letsGo};
    final paths = docs.map((doc) => _alertPostPath(doc.data())).whereType<String>().toSet()..removeAll(known.keys);
    _summaries.removeWhere((path,_)=>!paths.contains(path));
    _categoryCache.removeWhere((path,_)=>!paths.contains(path));
    final entries = await Future.wait(paths.map((path) async {
      if(_categoryCache.containsKey(path))return MapEntry<String,Object?>(path,_categoryCache[path]);
      try {
        final post = await communityDb.doc(path).get();
        final data=post.data();
        final category=data?['category'];
        if(mounted&&data!=null&&data['uid'] is String&&memberPublicPost(data,data['uid'] as String)){
          _summaries[path]=postBody(data);
        }
        if(mounted&&category is String)_categoryCache[path]=category;
        return MapEntry<String,Object?>(path, category);
      } catch (_) { return MapEntry<String,Object?>(path, null); }
    }));
    return {...known,...Map<String,Object?>.fromEntries(entries)};
  }
  Widget _empty(String title, String detail) => Center(child: Padding(
    padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircleAvatar(radius: 32, backgroundColor: Color(0xFFFFE9B2), child: Icon(Icons.notifications_none_rounded, color: brand, size: 31)),
      const SizedBox(height: 15), Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: brand)),
      const SizedBox(height: 6), Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
    ]),
  ));
  @override Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
    stream: _stream, builder: (context, snapshot) {
      if (snapshot.hasError) return _empty('Alerts unavailable', errorText(snapshot.error!));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final current = snapshot.data!;
      final unread = current.docs.where((d) => d.data()['read'] != true).toList()
        ..sort((a,b) => _seenTime(b.data()['createdAt']).compareTo(_seenTime(a.data()['createdAt'])));
      if (unread.isEmpty) return _empty('You’re all caught up!', 'New alerts will appear here.');
      if (!identical(_lastSnapshot, current) || _categories == null) {
        _lastSnapshot = current;
        _categories = _loadCategories(unread);
      }
      return FutureBuilder<Map<String,Object?>>(future: _categories, builder: (context, categories) {
        final map = categories.connectionState == ConnectionState.done ? (categories.data ?? <String,Object?>{}) : <String,Object?>{};
        final visible = unread.where((d) => noticeMatches(widget.filter,d.data()['kind'],d.data()['category'] ?? map[_alertPostPath(d.data())])).toList();
        if(visible.isEmpty)return _empty('No alerts here yet','New alerts will appear here.');
        final groups = groupUnreadAlerts(visible, (d) => d.data(), (d) => d.id);
        // Keep the existing bounded query and explicitly disclose a partial
        // count when the server's 50-notice window is full.
        final atLimit = current.docs.length >= 50;
        return Column(children: [
          if (atLimit) const Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Text('Showing 50 unread alerts. Counts cover loaded alerts.',
              style: TextStyle(fontSize: 11, color: Colors.black54))),
          Expanded(child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
            itemCount: groups.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (context, index) {
              final group = groups[index];
              final latest = group.first;
              final day=noticeDay(latest.data()['createdAt']);
              Widget section(Widget item)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                if(index==0||noticeDay(groups[index-1].first.data()['createdAt'])!=day)Padding(padding:const EdgeInsets.fromLTRB(6,7,0,9),child:Text(day,style:const TextStyle(color:brand,fontWeight:FontWeight.bold,fontSize:19))),
                item]);

              if(latest.data()['kind']=='nearby'&&_alertPostPath(latest.data())!=null){
                final data = latest.data();
                final category = (data['category'] ?? 'Local Help').toString();
                final isPlan = activityCategories.contains(category);
                final isService = category == 'Services' || category == 'Service';
                final isLearn = category == learnTeach;
                final label = isPlan ? letsGo : category;
                final accent = isPlan ? const Color(0xFF197C86) : isService ? const Color(0xFFA46B15) : isLearn ? const Color(0xFF315D91) : const Color(0xFF287653);
                final tint = isPlan ? const Color(0xFFE3F3F5) : isService ? const Color(0xFFFFF1D9) : isLearn ? const Color(0xFFE8EFF9) : const Color(0xFFE7F3EC);
                final symbol = isPlan ? Icons.groups_outlined : isService ? Icons.build_outlined : isLearn ? Icons.school_outlined : Icons.volunteer_activism_outlined;
                final body = _summaries[_alertPostPath(data)];
                const goldInk = Color(0xFF956719);
                return section(Card(
                  key: ValueKey(latest.id), color: Colors.white, elevation: 1,
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE0E4E8))),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(onTap: () {
                    communityOpen(context, NearbyPostPage(user: widget.user, ref: communityDb.doc(_alertPostPath(data)!)));
                    unawaited(_dismissPushNotice(widget.user.uid, latest.id));
                  }, child: Padding(padding: const EdgeInsets.all(13), child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(width: 44, height: 44, decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)), child: Icon(symbol, color: accent, size: 24)),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('New post near you', style: TextStyle(color: brand, fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(label, style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w600)),
                        ])),
                        const SizedBox(width: 6),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFD6A12C), shape: BoxShape.circle)),
                          const SizedBox(height: 6),
                          Text(replyTimeLabel(data['createdAt']), style: const TextStyle(color: Colors.black54, fontSize: 10)),
                        ]),
                      ]),
                      const SizedBox(height: 12),
                      Text(body != null && body.trim().isNotEmpty ? body : 'Open to view the new post.', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF172B3D), fontSize: 14, height: 1.35, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 6),
                      const Divider(color: Color(0xFFEDF0F3)),
                      Row(children: [
                        const Icon(Icons.location_on_outlined, color: goldInk, size: 17),
                        const SizedBox(width: 4),
                        Expanded(child: Text(data['zone']=='1' ? 'My Area · Within 0.5 km' : 'Nearby · Within 1.5 km', style: const TextStyle(color: Color(0xFF687581), fontSize: 11))),
                        const SizedBox(width: 6),
                        const Text('View post', style: TextStyle(color: goldInk, fontSize: 12, fontWeight: FontWeight.w700)),
                        const Icon(Icons.chevron_right, color: goldInk, size: 19),
                      ]),
                    ],
                  ))),
                ));
              }
              if(['interest_request','interest_cancel'].contains(latest.data()['kind'])) {
                final requested=latest.data()['kind']=='interest_request';
                return section(Card(child:ListTile(leading:Icon(requested?Icons.person_add_alt_1:Icons.cancel_outlined,color:brand),title:Text(requested?'New interest request':'Interest cancelled'),subtitle:Text(requested?'Someone wants to join your plan.':'The post owner cancelled your accepted interest.'),onTap:() async {
                  final path=_alertPostPath(latest.data());
                  if(requested&&path!=null)communityOpen(context,ActivityRequestsPage(question:communityDb.doc(path)));
                  await _dismissPushNotice(widget.user.uid,latest.id);
                })));
              }
              return section(ReplyNoticeTile(key: ValueKey((alertConversationKey(latest.data(), latest.id), latest.id)),
                user: widget.user, notices: group, category: map[_alertPostPath(latest.data())]));
            },
          )),
        ]);
      });
    },
  );
}
class ReplyNoticeTile extends StatefulWidget {
  const ReplyNoticeTile({super.key, required this.user, required this.notices, this.category});
  final User user;
  final List<QueryDocumentSnapshot<Map<String,dynamic>>> notices;
  final Object? category;
  QueryDocumentSnapshot<Map<String,dynamic>> get notice => notices.first;
  @override State<ReplyNoticeTile> createState() => _ReplyNoticeTileState();
}
class _ReplyNoticeTileState extends State<ReplyNoticeTile> {
  bool busy = false;
  late final _data = widget.notice.data();
  late final String? _path = _alertPostPath(_data);
  late final Object? _answerId = _data['answerId'];
  late final Object? _replyId = _data['replyId'];
  bool _validId(Object? id) => id is String && id.isNotEmpty && !id.contains('/');
  late final bool thanks=_data['kind']=='thanks';
  late final Object? _member=_data['planMember'];
  late final bool _valid = _path != null && (_member==null||_validId(_member)) && _validId(_answerId) && (_replyId == null || _validId(_replyId));
  late final Stream<DocumentSnapshot<Map<String,dynamic>>>? _preview = !_valid || thanks ? null : communityDb.doc(
    _member!=null?'$_path/activity_interest/$_member/messages/$_answerId':'$_path/answers/$_answerId${_replyId == null ? '' : '/private_replies/$_replyId'}').snapshots(includeMetadataChanges:true);
  Future<void> _dismiss({bool open = false}) async {
    if (busy || (open && !_valid)) return;
    // Capture only the alerts present when the user tapped. New arrivals
    // during the operation are not deleted by this batch.
    final selected = List.of(widget.notices);
    setState(() => busy = true);
    if (open) {
      final sender = _data['senderUid'];
      if(_member!=null){
        final ref=communityDb.doc(_path!);
        communityOpen(context,ActivityChatPage(question:ref,request:ref.collection('activity_interest').doc(_member as String),user:widget.user));
      }else {communityOpen(context, AnswersPage(question: communityDb.doc(_path!), user: widget.user,
        focusAnswer: _answerId as String, responderUid: _validId(sender) ? sender as String : null));}
    }
    try {
      final batch = communityDb.batch();
      for (final notice in selected) {
        batch.delete(notice.reference);
      }
      await batch.commit();
      for(final notice in selected) { await _cancelNoticeAlert(notice.id); }
    } catch (e) {
      if (mounted) message(context, errorText(e));
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> _confirmDismiss() async {
    if (busy) return;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Clear conversation alerts?'),
      content: const Text('This removes these alerts only. Your conversation will remain.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear'))],
    ));
    if (confirmed == true && mounted) await _dismiss();
  }
  @override Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
    stream: _preview, builder: (context, snapshot) {
      final item = snapshot.hasError||(_member!=null&&snapshot.data?.metadata.isFromCache!=false) ? null : snapshot.data?.data();
      final fallback = '${item?['author'] ?? 'Member'}';
      final uid = thanks?_data['senderUid']:item?['uid'] ?? (_member==null?_data['senderUid']:null);
      final label = thanks?'Helping Points':widget.category == null ? 'Message' : isActivity(widget.category) ? "Let's Go" : categoryLabel(widget.category);
      final count = widget.notices.length;
      final countLabel = count == 1 ? '1 reply' : '$count replies';
      return Material(
        color: Colors.white, elevation: 1, shadowColor: const Color(0x18082747),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE9E9EF))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: busy || !_valid ? null : () => _dismiss(open: true),
          onLongPress: busy ? null : _confirmDismiss,
          child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 9, 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            MemberProfileLink(viewer:widget.user,uid:uid,enabled:!busy && _valid,child:SyncedAvatar(viewer: widget.user, uid: uid, fallback: fallback, radius: 22)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MemberProfileLink(viewer:widget.user,uid:uid,enabled:!busy && _valid,child:SyncedAuthor(viewer: widget.user, uid: uid, fallback: fallback,
                builder: (name) => Text(thanks?'$name sent you a Thank You!':'$name replied', maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: brand, fontSize: 14, fontWeight: FontWeight.w700)))),
              const SizedBox(height: 4),
              Text(thanks?'You earned 10 Helping Points.':item == null ? (snapshot.connectionState == ConnectionState.waiting ? 'Loading message…' : 'Message unavailable') : _hiddenMessage(item,widget.user.uid)?'Message unavailable':'${item['text'] ?? ''}',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.35, color: Color(0xFF364152))),
              const SizedBox(height: 7),
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFFFFF2D2), borderRadius: BorderRadius.circular(12)),
                  child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: amberInk))),
                const Text('·', style: TextStyle(color: Colors.black45)),
                Text(replyTimeLabel(_data['createdAt']), style: const TextStyle(fontSize: 11, color: Colors.black54)),
              ]),
            ])),
            const SizedBox(width: 7),
            if (busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            else ...[
              Tooltip(message: '$count unread ${count == 1 ? 'reply' : 'replies'}', child: Container(
                constraints: const BoxConstraints(maxWidth: 100),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFFFE9B2), borderRadius: BorderRadius.circular(20)),
                child: Text(countLabel, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: brand, fontSize: 11, fontWeight: FontWeight.w700)),
              )),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right_rounded, size: 20, color: brand),
            ],
          ]),
        )),
      );
    },
  );
}

// Illustrations only: deliberately no tap handlers or activity filters.
class ActivityExamples extends StatelessWidget {
  const ActivityExamples({super.key});
  @override Widget build(BuildContext context) => Column(children: [
    for (final row in const <List<(String,IconData)>>[
      [('Sports',Icons.sports_tennis),('Gym',Icons.fitness_center),('Coffee',Icons.local_cafe_outlined),('Rides',Icons.directions_bike)],
      [('Walk',Icons.directions_walk),('Movies',Icons.movie_outlined),('Travel',Icons.luggage),('Hangout',Icons.people_outline)],
    ]) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
      for (final entry in row) Expanded(child: Column(children: [Icon(entry.$2,color:brand,size:25),const SizedBox(height:4),Text(entry.$1,style:const TextStyle(fontSize:11),textAlign:TextAlign.center)])),
    ])),
  ]);
}

void _writeInterestNotice(Transaction tx, DocumentReference<Map<String,dynamic>> post, String recipient, String sender, String member, String kind) {
  final notice = kind == 'interest_cancel'
      ? noticesFor(recipient).doc('cancel_${post.id}_$member')
      : noticesFor(recipient).doc();
  if (kind == 'interest_request') {
    tx.set(post.collection('interest_limits').doc(member), {
      'sentAt':FieldValue.serverTimestamp(), 'noticeId':notice.id,
    });
  }
  tx.set(notice, {'kind':kind,'senderUid':sender,'planMember':member,'questionPath':post.path,'areaId':post.parent.parent!.id,'questionId':post.id,'createdAt':FieldValue.serverTimestamp(),'read':false});
}

class _PlanUnreadCount extends StatefulWidget {
  const _PlanUnreadCount({required this.request,required this.uid,required this.builder});
  final DocumentReference<Map<String,dynamic>> request;
  final String uid;
  final Widget Function(int) builder;
  @override State<_PlanUnreadCount> createState()=>_PlanUnreadCountState();
}
class _PlanUnreadCountState extends State<_PlanUnreadCount>{
  late var stream=widget.request.collection('messages').orderBy('createdAt',descending:true).limit(50).snapshots();
  @override void didUpdateWidget(covariant _PlanUnreadCount oldWidget){super.didUpdateWidget(oldWidget);if(oldWidget.request!=widget.request)stream=widget.request.collection('messages').orderBy('createdAt',descending:true).limit(50).snapshots();}
  @override Widget build(BuildContext context)=>StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stream,builder:(context,s)=>widget.builder(s.data?.docs.where((d)=>!_hiddenMessage(d.data(),widget.uid)&&d.data()['uid']!=widget.uid&&d.data()['seenAt']==null).length??0));
}
class ActivityInterestButton extends StatefulWidget {
  const ActivityInterestButton({super.key, required this.question, required this.user, required this.owner, this.closed = false, this.blocked=const <String>{},this.likeButton});
  final DocumentReference<Map<String, dynamic>> question;
  final User user;
  final bool owner, closed;
  final Set<String> blocked;
  final Widget? likeButton;
  @override State<ActivityInterestButton> createState() => _ActivityInterestButtonState();
}
class _ActivityInterestButtonState extends State<ActivityInterestButton> {
  bool busy = false;
  CollectionReference<Map<String, dynamic>> get requests => widget.question.collection('activity_interest');
  late Stream<QuerySnapshot<Map<String, dynamic>>> ownerStream;
  late Stream<DocumentSnapshot<Map<String, dynamic>>> memberStream;
  void configureStreams() {
    ownerStream = requests.limit(100).snapshots();
    memberStream = requests.doc(widget.user.uid).snapshots();
  }
  @override void initState() { super.initState(); configureStreams(); }
  @override void didUpdateWidget(covariant ActivityInterestButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question != widget.question || oldWidget.user.uid != widget.user.uid) configureStreams();
  }
  Future<void> send(bool exists) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final ref = requests.doc(widget.user.uid);
      if (exists) {
        await FirebaseFirestore.instance.runTransaction((tx) async {
          final current = await tx.get(ref);
          if (current.exists && ['pending','declined'].contains(current.data()?['status'])) tx.delete(ref);
        });
      } else {
        if (!await categorySafetyCheck(context, letsGo, interest: true) || !mounted) return;
        final name = await currentAuthor(widget.user);
        await FirebaseFirestore.instance.runTransaction((tx) async {
          final current = await tx.get(ref);
          final post = await tx.get(widget.question);
          if (!current.exists) {
            final stamp = await tx.get(widget.question.collection('interest_limits').doc(widget.user.uid));
            final last = stamp.data()?['sentAt'];
            if (last is Timestamp) {
              final age = DateTime.now().difference(last.toDate()).inSeconds;
              if (age >= 0 && age < 30) {
                throw Exception('Please wait ${30-age} seconds before requesting again.');
              }
            }
            tx.set(ref, {'name': name, 'status': 'pending', 'createdAt': FieldValue.serverTimestamp(), 'adultDeclared': true, 'safetyAccepted': true});
            _writeInterestNotice(tx,widget.question,post.data()!['uid'] as String,widget.user.uid,widget.user.uid,'interest_request');
          }
        });
      }
    } catch (e) { if (mounted) message(context, errorText(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> endPlan() async {
    if (busy || widget.closed) return;
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('End plan?'),
      content: const Text('New interest requests will stop. Existing accepted conversations will remain available.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('End Plan'))],
    ));
    if (confirm != true || !mounted || busy) return;
    setState(() => busy = true);
    try { await widget.question.update({'planClosed': true, 'endedAt': FieldValue.serverTimestamp()}); }
    catch (e) { if (mounted) message(context, errorText(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  void openRequests({bool acceptedOnly = false}) => communityOpen(context, ActivityRequestsPage(question: widget.question, acceptedOnly: acceptedOnly, closed: widget.closed));
  Widget replyRow({VoidCallback? onReplies,String? label,int unread=0,bool capped=false})=>Row(children:[
    if(widget.likeButton!=null)widget.likeButton!,
    if(onReplies!=null)...[const SizedBox(width:4),_chatControl(onReplies,_planLabel(unread,ownerLabel:label,capped:capped))]
  ]);
  Widget _ownerUnread(List<QueryDocumentSnapshot<Map<String,dynamic>>> docs,int i,int total,String label,bool capped){
    if(i>=docs.length)return replyRow(onReplies:()=>openRequests(acceptedOnly:true),label:label,unread:total,capped:capped);
    return _PlanUnreadCount(request:docs[i].reference,uid:widget.user.uid,builder:(n)=>_ownerUnread(docs,i+1,total+n,label,capped));
  }
  @override Widget build(BuildContext context) {
    if (widget.owner) {
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ownerStream,
      builder: (context, s) {
        final docs = s.data?.docs;
        final pending = docs?.where((d) => d.data()['status'] == 'pending').length;
        final accepted = docs?.where((d) => d.data()['status'] == 'accepted').length;
        final capped = (docs?.length ?? 0) >= 100;
        final hasPending = (pending ?? 0) > 0;
        final requestLabel = pending == null ? 'View Requests' : hasPending ? 'New Requests ($pending${capped ? '+' : ''})' : 'View Requests (0)';
        final replyLabel=accepted==null?(s.hasError?'Replies':PostConversationLabel.loading):'Replies ($accepted${capped?'+':''})';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () => openRequests(),
              style: OutlinedButton.styleFrom(foregroundColor: hasPending ? Colors.red.shade700 : brand, backgroundColor: hasPending ? const Color(0xFFFFEEEE) : const Color(0xFFF5F7FA), side: BorderSide(color: hasPending ? Colors.red.shade700 : const Color(0xFFD7E0E8)), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)), minimumSize: const Size(0, 38)),
              icon: const Icon(Icons.people_outline, size: 15),
              label: Text(requestLabel, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            )),
            if (!widget.closed) ...[
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(
                onPressed: busy ? null : endPlan,
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF5E5C7), foregroundColor: const Color(0xFF945200), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)), minimumSize: const Size(0, 38)),
                icon: const Icon(Icons.flag_outlined, size: 15),
                label: const Text('End Plan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              )),
            ],
          ]),
          const Divider(height: 12, color: Color(0xFFE5EAF0)),
          _ownerUnread(docs?.where((d)=>d.data()['status']=='accepted'&&!widget.blocked.contains(d.id)).toList()??[],0,0,replyLabel,capped),
        ]);
      },
    );
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(stream: memberStream, builder: (context, s) {
      if (s.hasError) return Column(children: [const Text('Interest unavailable', style: TextStyle(fontSize: 12)), replyRow()]);
      if (!s.hasData) return Column(children: [const LinearProgressIndicator(minHeight: 2), replyRow()]);
      final exists = s.data!.exists;
      final status = s.data!.data()?['status'];
      if (status == 'accepted') {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 6),
        const Text('Interest accepted', style: TextStyle(fontSize: 12, color: Color(0xFF087B80), fontWeight: FontWeight.w600)),
        _PlanUnreadCount(request:requests.doc(widget.user.uid),uid:widget.user.uid,builder:(n)=>replyRow(unread:n,onReplies: () => communityOpen(context, ActivityChatPage(question: widget.question, request: requests.doc(widget.user.uid), user: widget.user)))),
      ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.closed) const Text('Plan ended', style: TextStyle(fontSize: 12))
        else if (!exists) Align(alignment: Alignment.centerRight, child: FilledButton.tonalIcon(onPressed: busy ? null : () => send(false), icon: const Icon(Icons.person_add_alt_1, size: 16), label: const Text("I'm Interested")))
        else if (status == 'pending' || status == 'declined') Container(
          padding: const EdgeInsets.all(10), margin: const EdgeInsets.only(top:8),
          decoration: BoxDecoration(color: const Color(0xFFFFF7E5), borderRadius: BorderRadius.circular(12)),
          child: Row(children:[Icon(status == 'pending' ? Icons.schedule : Icons.info_outline, color:brand), const SizedBox(width:8),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(status == 'pending' ? 'Request pending' : 'Request declined',style:const TextStyle(color:brand,fontWeight:FontWeight.w700)),
              Text(status == 'pending' ? 'Waiting for the post owner to accept.' : 'The post owner declined your request.',style:const TextStyle(fontSize:12))])),
            TextButton(onPressed:busy?null:() => send(true),child:Text(status == 'pending' ? 'Withdraw' : 'Clear'))]))
        else if(status=='cancelled') const Text('The post owner cancelled your interest.')
        else const Text('Request status unavailable'),
        replyRow(),
      ]);
    });
  }
}
class ActivityRequestsPage extends StatefulWidget {
  const ActivityRequestsPage({super.key, required this.question, this.acceptedOnly = false, this.closed = false});
  final DocumentReference<Map<String, dynamic>> question;
  final bool acceptedOnly, closed;
  @override State<ActivityRequestsPage> createState() => _ActivityRequestsPageState();
}
class _ActivityRequestsPageState extends State<ActivityRequestsPage> {
  final busy = <String>{};
  late final stream = widget.question.collection('activity_interest').limit(100).snapshots();
  late final originalPost = widget.question.snapshots();
  Future<void> respond(DocumentReference<Map<String,dynamic>> ref, String status) async {
    if (busy.contains(ref.id)) return;
    setState(() => busy.add(ref.id));
    try {
      if (status == 'declined' || status == 'cancelled') {
        final confirmed = await showDialog<bool>(context: context, builder: (dialog) =>
          AlertDialog(title: Text(status=='cancelled'?'Cancel accepted interest?':'Decline request?'),
            content: Text(status=='cancelled'?'This conversation will close and the member will be notified.':'This person will see that their request was declined.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(status=='cancelled'?'Cancel interest':'Decline')),
            ]));
        if (!mounted || confirmed != true) return;
      }
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final post = await tx.get(widget.question);
        final current = await tx.get(ref);
        if(status=='cancelled') {
          if(current.data()?['status']!='accepted')throw Exception('This interest is no longer accepted.');
          tx.update(ref, {'status':status});
          _writeInterestNotice(tx,widget.question,ref.id,post.data()!['uid'] as String,ref.id,'interest_cancel');
        } else {
          if (post.data()?['planClosed'] == true || current.data()?['status'] != 'pending') throw Exception('This request is no longer pending.');
          tx.update(ref, {'status':status});
        }
      });
    } catch(e) { if(mounted) message(context,errorText(e)); }
    finally { if(mounted) setState(() => busy.remove(ref.id)); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    backgroundColor: _postBackground,
    appBar: AppBar(title: Text(widget.acceptedOnly ? 'Replies' : 'Interest Requests')),
    body: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stream,builder:(context,s){
      if(s.hasError) return Center(child:Text(errorText(s.error!)));
      if(!s.hasData) return const Center(child:CircularProgressIndicator());
      final viewer=FirebaseAuth.instance.currentUser;
      if(viewer==null) return const Center(child:Text('Please sign in again.'));
      final docs=s.data!.docs.where((d)=>!widget.acceptedOnly||d.data()['status']=='accepted').toList();
      int rank(String status)=>status=='pending'?0:status=='accepted'?1:2;
      docs.sort((a,b){final r=rank('${a.data()['status']}').compareTo(rank('${b.data()['status']}')); if(r!=0)return r; final at=a.data()['createdAt'],bt=b.data()['createdAt']; return (bt is Timestamp?bt.millisecondsSinceEpoch:0).compareTo(at is Timestamp?at.millisecondsSinceEpoch:0);});
      if (widget.acceptedOnly) {
        return Column(children:[
        StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:originalPost,builder:(context,p){
          final d=p.data?.data();
          return d==null?const SizedBox.shrink():Container(width:double.infinity,color:Colors.white,
            padding:const EdgeInsets.symmetric(horizontal:16,vertical:12),
            child:Text(postBody(d),style:PostTypeStyle.body));
        }),
        const Divider(height:1),Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[Text('Conversation (${docs.length}${s.data!.docs.length>=100?'+':''})',style:const TextStyle(color:brand,fontWeight:FontWeight.w800)),const SizedBox(height:8),if(docs.isEmpty)const Text('No accepted conversations yet.'),for(final doc in docs)_ActivityConversationTile(key:ValueKey(doc.id),viewer:viewer,question:widget.question,request:doc)]))]);
      }
      if(docs.isEmpty) return Center(child:Text(widget.acceptedOnly?'No accepted conversations yet.':'No interest requests yet.'));
      return ListView(padding:const EdgeInsets.all(14),children:[
        if(!widget.acceptedOnly) Padding(padding:const EdgeInsets.only(bottom:12),child:Text('Review requests to join your plan. Accept to start a private conversation.',style:TextStyle(color:Colors.grey.shade700))),
        for(final doc in docs) requestCard(viewer,doc),
        if(s.data!.docs.length>=100) const Text('Showing up to 100 requests.'),
      ]);
    }));
  Widget requestCard(User viewer, QueryDocumentSnapshot<Map<String,dynamic>> doc) {
    final data=doc.data(); final status=data['status']; final name='${data['name']??'Member'}';
    final pending=status=='pending', accepted=status=='accepted';
    final ink=accepted?const Color(0xFF087B80):pending?amberInk:Colors.grey.shade700;
    return Container(margin:const EdgeInsets.only(bottom:12),padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0xFFE1E7EF))),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      InkWell(onTap:()=>communityOpen(context,PublicMemberPage(user:viewer,uid:doc.id)),
        child:Row(children:[SyncedAvatar(viewer:viewer,uid:doc.id,fallback:name,radius:25),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        SyncedAuthor(viewer:viewer,uid:doc.id,fallback:name,builder:(n)=>Text(n,style:const TextStyle(color:brand,fontSize:16,fontWeight:FontWeight.w700))),
        Text(replyTimeLabel(data['createdAt']),style:const TextStyle(fontSize:12,color:Colors.black54))])),
        Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),decoration:BoxDecoration(color:ink.withValues(alpha: .09),borderRadius:BorderRadius.circular(20)),child:Text(pending?'Pending':accepted?'Accepted':status=='declined'?'Declined':'Unavailable',style:TextStyle(color:ink,fontSize:12,fontWeight:FontWeight.w600)))])),
      if(busy.contains(doc.id)) const LinearProgressIndicator(),
      if(pending&&!widget.closed&&!widget.acceptedOnly)...[const SizedBox(height:14),Row(children:[
        Expanded(child:OutlinedButton(onPressed:busy.contains(doc.id)?null:()=>respond(doc.reference,'declined'),child:const Text('Decline'))),const SizedBox(width:10),
        Expanded(child:FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:brand,foregroundColor:Colors.white),onPressed:busy.contains(doc.id)?null:()=>respond(doc.reference,'accepted'),icon:const Icon(Icons.check,size:18),label:const Text('Accept')))])],
      if(accepted)...[const SizedBox(height:12),Row(children:[Expanded(child:FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:brand,foregroundColor:Colors.white),onPressed:()=>communityOpen(context,ActivityChatPage(question:widget.question,request:doc.reference,user:viewer)),icon:const Icon(Icons.chat_bubble_outline,size:16),label:const Text('Open chat'))),const SizedBox(width:8),Expanded(child:OutlinedButton(onPressed:busy.contains(doc.id)?null:()=>respond(doc.reference,'cancelled'),child:const Text('Cancel interest')))]),_PlanUnreadCount(request:doc.reference,uid:viewer.uid,builder:(n)=>n>0?_unreadLabel(n):const SizedBox.shrink())],
    ]));
  }
}

class _ActivityConversationTile extends StatefulWidget {
  const _ActivityConversationTile({super.key,required this.viewer,required this.question,required this.request});
  final User viewer;
  final DocumentReference<Map<String,dynamic>> question;
  final QueryDocumentSnapshot<Map<String,dynamic>> request;
  @override State<_ActivityConversationTile> createState()=>_ActivityConversationTileState();
}
class _ActivityConversationTileState extends State<_ActivityConversationTile>{
  late final messages=widget.request.reference.collection('messages').orderBy('createdAt',descending:true).limit(50).snapshots();
  @override Widget build(BuildContext context)=>StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:messages,builder:(context,s){
    final docs=s.data?.docs??[];
    final visible=docs.where((d)=>!_hiddenMessage(d.data(),widget.viewer.uid));
    final latest=visible.isEmpty?null:visible.first.data();
    final unread=visible.where((d)=>d.data()['uid']!=widget.viewer.uid&&d.data()['seenAt']==null).length;
    final name='${widget.request.data()['name']??'Member'}';
    return Card(color:Colors.white,margin:const EdgeInsets.only(bottom:6),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13),side:const BorderSide(color:Color(0xFFE1E7EE))),child:Row(children:[
      Expanded(child:InkWell(onTap:()=>communityOpen(context,ActivityChatPage(question:widget.question,request:widget.request.reference,user:widget.viewer)),child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        MemberProfileLink(viewer:widget.viewer,uid:widget.request.id,child:SyncedAvatar(viewer:widget.viewer,uid:widget.request.id,fallback:name,radius:23)),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          MemberProfileLink(viewer:widget.viewer,uid:widget.request.id,child:SyncedAuthor(viewer:widget.viewer,uid:widget.request.id,fallback:name,builder:(n)=>Text(n,style:const TextStyle(color:brand,fontWeight:FontWeight.w800)))),
          const SizedBox(height:4),Text(s.hasError?'Preview unavailable':latest==null?'Start a conversation':"${latest['uid']==widget.viewer.uid?'You: ':''}${latest['text']??''}",maxLines:2,overflow:TextOverflow.ellipsis),
          Text(replyTimeLabel(latest?['createdAt']??widget.request.data()['createdAt']),style:const TextStyle(fontSize:10,color:Colors.black54))])),
        if(unread>0)_pendingBadge(unread,capped:docs.length==50),const SizedBox(width:4),const Icon(Icons.chevron_right,size:19,color:brand)])))),
      PopupMenuButton<String>(onSelected:(v){if(v=='profile')communityOpen(context,PublicMemberPage(user:widget.viewer,uid:widget.request.id));if(v=='report')reportContent(context,widget.viewer,widget.question.path);},itemBuilder:(_)=>const [PopupMenuItem(value:'profile',child:Text('View profile')),PopupMenuItem(value:'report',child:Text('Report'))])
    ]));
  });
}

bool endedPlanExpired(Map<String,dynamic> data, DateTime now) {
  final ended = data['endedAt'];
  return isActivity(data['category']) && data['planClosed'] == true && ended is Timestamp && !now.isBefore(ended.toDate().add(const Duration(hours: 48)));
}

class ActivityChatPage extends StatefulWidget {
 const ActivityChatPage({super.key,required this.question,required this.request,required this.user});
 final DocumentReference<Map<String,dynamic>> question,request;final User user;
 @override State<ActivityChatPage> createState()=>_ActivityChatPageState();
}
final _openPlans=<_ActivityChatPageState>{};
class _ActivityChatPageState extends State<ActivityChatPage> with WidgetsBindingObserver{
 final proof=ValueNotifier<String?>(null);
 @override void initState(){super.initState();_openPlans.add(this);WidgetsBinding.instance.addObserver(this);}
 int epoch=0;
 @override void didChangeAppLifecycleState(AppLifecycleState state){
   if(state==AppLifecycleState.resumed&&mounted)setState(()=>epoch++);
 }

 final text=TextEditingController();bool busy=false;
 @override void dispose(){proof.dispose();_openPlans.remove(this);WidgetsBinding.instance.removeObserver(this);text.dispose();super.dispose();}
 Future<void> send()async{final value=text.text.trim();if(busy||value.isEmpty||value.length>500)return;if(containsAbuse(value)){message(context,'Please use respectful language.');return;}setState(()=>busy=true);try{await _checkLocalbyText(value);if(!mounted)return;final post=await widget.question.get(const GetOptions(source:Source.server));final owner=post.data()?['uid'];if(owner is! String)throw StateError('Plan unavailable');final recipient=widget.user.uid==widget.request.id?owner:widget.request.id;final msg=widget.request.collection('messages').doc();final batch=communityDb.batch();batch.set(msg,{'uid':widget.user.uid,'author':await currentAuthor(widget.user),'text':value,'createdAt':FieldValue.serverTimestamp()});batch.set(noticesFor(recipient).doc(msg.id),{'kind':'plan_message','senderUid':widget.user.uid,'planMember':widget.request.id,'questionPath':widget.question.path,'areaId':widget.question.parent.parent!.id,'questionId':widget.question.id,'answerId':msg.id,'createdAt':FieldValue.serverTimestamp(),'read':false});await batch.commit();if(mounted&&text.text.trim()==value){text.clear();if(older.isNotEmpty)move();}}catch(e){if(mounted)message(context,errorText(e));}finally{if(mounted)setState(()=>busy=false);}}
 late final postStream = widget.question.snapshots();
 late final requestStream = widget.request.snapshots();
 final older=<DocumentSnapshot<Map<String,dynamic>>>[];
 Stream<QuerySnapshot<Map<String,dynamic>>> page(){
   var query=widget.request.collection('messages').orderBy('createdAt',descending:true);
   if(older.isNotEmpty)query=query.startAfterDocument(older.last);
   return query.limit(50).snapshots(includeMetadataChanges:true);
 }
 late var messagesStream=page();
 void move([DocumentSnapshot<Map<String,dynamic>>? cursor]){
   setState((){
     if(cursor!=null){older.add(cursor);}else{older.clear();}
     messagesStream=page();
   });
 }
 final marking=<String>{};
 Future<void> mark(QueryDocumentSnapshot<Map<String,dynamic>> doc)async{
   if(!mounted||ModalRoute.of(context)?.isCurrent!=true||
     WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed||
     FirebaseAuth.instance.currentUser?.uid!=widget.user.uid||
     doc.data()['uid']==widget.user.uid||doc.data()['seenAt']!=null||!marking.add(doc.id)) {
     return;
   }
   try{await doc.reference.update({'seenAt':FieldValue.serverTimestamp()});await _dismissPushNotice(widget.user.uid,doc.id);}
   catch(e){_pushLog('plan read receipt',e);}
   finally{marking.remove(doc.id);}
 }
 Widget bubble(List<_ChatDoc> docs,int i,int lastRead){
   final doc=docs[i];
   final body=_messageBubble(widget.user,widget.user.uid!=widget.request.id,docs,i,lastRead);
   if(doc.data()['uid']==widget.user.uid||doc.data()['seenAt']!=null)return body;
   return VisibilityDetector(key:ValueKey('$epoch:${identityHashCode(this)}:${doc.reference.path}'),
     onVisibilityChanged:(v){if(v.visibleFraction>=.5)unawaited(mark(doc));},child:body);
 }
 @override Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: postStream, builder: (context, post) {
   final data = post.data?.data();
   final peer = widget.user.uid == widget.request.id ? (data?['uid']) : widget.request.id;
   return Scaffold(backgroundColor: _postBackground, appBar: AppBar(titleSpacing:0,title: MemberProfileLink(viewer:widget.user,uid:peer,sourcePost:widget.user.uid==widget.request.id?widget.question:null,child:Row(children: [
     SyncedAvatar(viewer:widget.user,uid:peer,fallback:'Member',radius:15),const SizedBox(width:5),
     Expanded(child:SyncedAuthor(viewer:widget.user,uid:peer,fallback:'Conversation',builder:(name)=>_withMedal(widget.user,peer,Text(name,style:const TextStyle(fontSize:16),overflow:TextOverflow.ellipsis))))])), actions:[
     if(peer is String&&peer!=widget.user.uid)_SendThanks(key:ValueKey((widget.question.path,peer)),user:widget.user,post:widget.question,peer:peer,proof:proof),
     PopupMenuButton<String>(onSelected:(action){
       if(action=='report')reportContent(context,widget.user,widget.question.path);
       if(action=='block'&&peer is String)toggleBlock(context,widget.user,peer,false);
     },itemBuilder:(_)=>[const PopupMenuItem(value:'report',child:Text('Report')),
       if(peer is String&&peer!=widget.user.uid)const PopupMenuItem(value:'block',child:Text('Block member'))])
   ]), body: SafeArea(child: post.hasError ? const Center(child: Text('Conversation unavailable.')) : data == null ? const Center(child: CircularProgressIndicator()) : StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: requestStream, builder: (context, gate) {
     if (gate.hasError || data['status']!='approved') return const Center(child: Text('Conversation unavailable.'));
     if (!gate.hasData) return const Center(child: CircularProgressIndicator());
     if (gate.data!.data()?['status'] != 'accepted') return const Center(child: Text('Interest must be accepted.'));
     return FixedReplyLayout(preview:postBody(data),post: Container(width:double.infinity,color:Colors.white,
       padding:const EdgeInsets.symmetric(horizontal:16,vertical:12),
       child:Text(postBody(data),style:PostTypeStyle.body)), conversation: Column(children: [
       Expanded(child: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(key:ValueKey(older.length),stream: messagesStream, builder: (context, s) {
         if (s.hasError) return const Center(child: Text('Conversation unavailable.'));
         if (!s.hasData||s.data!.metadata.isFromCache) return const Center(child: CircularProgressIndicator());
         final page=s.data!.docs;
         final docs=page.where((d)=>!_hiddenMessage(d.data(),widget.user.uid)).toList();
         final lastRead=_lastReadIndex(docs,widget.user.uid);
         final authors=docs.where((d)=>!d.metadata.hasPendingWrites).map((d)=>d.data()['uid']).toSet();
         WidgetsBinding.instance.addPostFrameCallback((_){
           if(mounted&&authors.containsAll([widget.user.uid,peer]))proof.value='plan';
         });
         return Column(children:[
           if(older.isNotEmpty)TextButton(onPressed:()=>move(),child:const Text('Back to latest')),
           Expanded(child:ListView.builder(reverse:true,padding:const EdgeInsets.all(8),
             itemCount:docs.length+(page.length==50?1:0),itemBuilder:(context,i)=>i==docs.length?
               TextButton(onPressed:()=>move(page.last),child:const Text('Older messages')):KeyedSubtree(key:ValueKey(docs[i].reference.path),child:bubble(docs,i,lastRead))))
         ]);
       })),
       _PrivacyLine(widget.user,peer),
       ConversationComposer(controller: text, busy: busy, onSend: send, keepKeyboard: true),
     ]));
   })));
 });
}

bool noticeMatches(String filter,Object? kind,Object? category){
 if(filter=='Nearby posts')return kind=='nearby';
 if(filter=='Thanks')return kind=='thanks';
 if(filter=='Messages')return kind!='nearby'&&kind!='thanks';
 return matchesFeedCategory(filter,category);
}

// Record neighbourhood IDs only. Browsing another area never changes alerts.
Future<void> _syncZones(String uid,String home,List<String> inner,List<String> outer) async {
 try{
 final prefs=await SharedPreferences.getInstance();
 if(FirebaseAuth.instance.currentUser?.uid!=uid||locationKey(prefs.getString('lucalby_${uid}_city')??'',prefs.getString('lucalby_${uid}_area')??'')!=home)return;
 await communityDb.collection('localby_alert_zones').doc(uid).set({
 'home':home,'inner':inner.toSet().toList(),'outer':outer.toSet().toList(),'updatedAt':FieldValue.serverTimestamp()});
 }catch(e){_pushLog('nearby subscriptions',e);}
}

class NearbyPostPage extends StatelessWidget{
 const NearbyPostPage({super.key,required this.user,required this.ref});
 final User user;
 final DocumentReference<Map<String,dynamic>> ref;
 @override Widget build(BuildContext context)=>Scaffold(backgroundColor: _postBackground, appBar:AppBar(title:const Text('Nearby post')),
 body:StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:ref.snapshots(includeMetadataChanges:true),builder:(context,s){
 const unavailable=Center(child:Text('This post is no longer available.'));
 if(s.hasError)return unavailable;
 if(!s.hasData||s.data!.metadata.isFromCache)return const Center(child:Text('Waiting for a connection…'));
 final d=s.data!.data();final uid=d?['uid'];
 if(d==null||uid is! String||!memberPublicPost(d,uid)||user.uid==uid)return unavailable;
 return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:blocksFor(user.uid).doc(uid).snapshots(includeMetadataChanges:true),builder:(context,b){
 if(b.hasError||b.data?.exists==true)return unavailable;
 if(!b.hasData||b.data!.metadata.isFromCache)return const Center(child:CircularProgressIndicator());
 return ListView(padding:const EdgeInsets.all(18),children:[
 ListTile(onTap:()=>communityOpen(context,PublicMemberPage(user:user,uid:uid,sourcePost:ref)),
 horizontalTitleGap:11,leading:SyncedAvatar(radius:21,viewer:user,uid:uid,fallback:'Member'),title:SyncedAuthor(viewer:user,uid:uid,fallback:'Member',builder:(n)=>Text(n,style:PostTypeStyle.name))),
 postTags(d),const SizedBox(height:12),Text(postBody(d),style:PostTypeStyle.body),const SizedBox(height:20),
 if(isActivity(d['category']))ActivityInterestButton(question:ref,user:user,owner:false,closed:d['planClosed']==true)
 else FilledButton(onPressed:()=>communityOpen(context,AnswersPage(question:ref,user:user)),child:const Text('Message'))
 ]);
 });
 }));
}
