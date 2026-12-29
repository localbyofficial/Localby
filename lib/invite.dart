part of 'main.dart';

const _releaseRoot = 'https://github.com/$_releaseRepo/releases';
const _apkDownload = '$_releaseRoot/latest/download/Localby.apk';

String? landingLink(String raw){
  if (!_releaseConfigured && raw.startsWith(_releaseRoot)) return null;
  // Upgrade old Localby release overrides as well as the default QR link.
  if (raw == _releaseRoot || raw == '$_releaseRoot/latest' || raw == _apkDownload) {
    return _apkDownload;
  }
  final releasePrefix = '$_releaseRoot/';
  if (raw.startsWith(releasePrefix)) {
    final path = raw.substring(releasePrefix.length);
    if (RegExp(r'^tag/[vV]?[0-9]+(?:\.[0-9]+){0,2}$').hasMatch(path) ||
        RegExp(r'^download/[vV]?[0-9]+(?:\.[0-9]+){0,2}/Localby\.apk$').hasMatch(path)) {
      return _apkDownload;
    }
  }
  final uri=Uri.tryParse(raw);
  if(uri==null||uri.scheme!='https'||uri.userInfo.isNotEmpty||uri.hasQuery||uri.hasFragment||
      !uri.host.contains('.')||RegExp(r'\s').hasMatch(raw)||uri.path.toLowerCase().endsWith('.apk')||
      RegExp(r'(^|\.)(example\.(org|com|net)|invalid|test|localhost)$').hasMatch(uri.host)) {
    return null;
  }
  return uri.toString();
}
class InvitePage extends StatefulWidget{
  const InvitePage({super.key, this.landingUrl = _apkDownload});
  final String landingUrl;
  @override State<InvitePage> createState()=>_InviteState();
}
class _InviteState extends State<InvitePage>{
  String? get link => landingLink(widget.landingUrl);
  final qr=GlobalKey();
  bool busy=false;
  Future<void> act(int action)async{
    final url=link;
    if(busy||url==null)return;
    setState(()=>busy=true);
    try{
      if(action==1){
        await Clipboard.setData(ClipboardData(text:url));
        if(mounted)message(context,'Invite link copied.');
        return;
      }
      XFile? file;
      if(action==2){
        await WidgetsBinding.instance.endOfFrame;
        if(!mounted)return;
        final boundary=qr.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image=await boundary.toImage(pixelRatio:4);
        try{
          final data=await image.toByteData(format:ui.ImageByteFormat.png);
          file=XFile.fromData(data!.buffer.asUint8List(),mimeType:'image/png',name:'Localby.png');
        }finally{image.dispose();}
      }
      if(!mounted)return;
      final result=await SharePlus.instance.share(ShareParams(
        text:'Join me on Localby! $tagline\nDownload Localby for Android\n$url',
        files:file==null?null:[file],fileNameOverrides:file==null?null:['Localby.png']));
      if(mounted&&result.status==ShareResultStatus.unavailable)message(context,'Sharing unavailable. Try copying the link.');
    }catch(_){if(mounted)message(context,'Could not share. Please try again.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final enabled=link!=null&&!busy;
    return Scaffold(backgroundColor:Colors.white,appBar:AppBar(title:const Text('Invite Friends'),
      foregroundColor:Colors.white,backgroundColor:brand),body:SafeArea(child:SingleChildScrollView(
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Image.asset('assets/localby_welcome_final.webp',width:double.infinity,fit:BoxFit.fitWidth),
        Center(
      child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:Padding(padding:const EdgeInsets.all(16),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('Invite friends to Localby',textAlign:TextAlign.center,style:TextStyle(color:brand,fontWeight:FontWeight.w900,fontSize:24)),
        Text(tagline,textAlign:TextAlign.center,style:TextStyle(fontFamily:_brandTypeface)),const SizedBox(height:16),
        if(link!=null)...[
          Center(child:Container(decoration:BoxDecoration(border:Border.all(color:gold,width:3),borderRadius:BorderRadius.circular(16)),
            padding:const EdgeInsets.all(3),child:RepaintBoundary(key:qr,child:ColoredBox(color:Colors.white,
              child:QrImageView(data:link!,size:204,padding:const EdgeInsets.all(24),backgroundColor:Colors.white))))),
          const SizedBox(height:8),const Text('Scan to download Localby',textAlign:TextAlign.center)
        ]else const Padding(padding:EdgeInsets.all(20),child:Text('Invites will be available once the download page is ready.',textAlign:TextAlign.center)),
        const SizedBox(height:14),
        FilledButton.icon(style:authButton(),onPressed:enabled?()=>act(0):null,
          icon:const Icon(Icons.share_outlined,color:gold),label:const Text('Share Invite')),
        for(final i in [1,2])ListTile(enabled:enabled,onTap:()=>act(i),leading:Icon(i==1?Icons.link:Icons.qr_code),
          title:Text(i==1?'Copy Invite Link':'Share QR Code'),trailing:const Icon(Icons.chevron_right)),
      ])))),
    ]))));
  }
}
