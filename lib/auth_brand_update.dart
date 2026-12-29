part of 'main.dart';

Future<bool> _emailOtpRequest(User user, String action, [String? code]) async {
  final token = await user.getIdToken().timeout(const Duration(seconds: 20));
  if (token == null || token.isEmpty) throw Exception('Please sign in again.');
  final response = await http.post(Uri.parse('https://us-central1-my-local-buddy.cloudfunctions.net/emailOtp'), headers: {'Authorization':'Bearer $token','Content-Type':'application/json'}, body: jsonEncode({'action':action, 'code': ?code})).timeout(const Duration(seconds:35));
  if (response.statusCode == 200) {
    final data = jsonDecode(response.body);
    if (data is Map && data['verified']==true) return true;
    if (data is Map && action=='send' && data['sent']==true) return false;
    throw Exception('Email verification service returned an unexpected response. Please retry.');
  }
  String? reason;
  String? errorCode;
  try {
    final data = jsonDecode(response.body);
    if (data is Map) {
      if (data['message'] is String) reason = data['message'];
      final identifier = data['code'] ?? data['error'];
      if (identifier is String) errorCode = identifier;
    }
  } on FormatException {
    // A non-JSON gateway response should not mask the HTTP status.
  }
  final status = response.statusCode;
  if (status == 429) throw Exception('Too many OTP attempts. Please wait before trying again.');
  if (status >= 500 || status == 404) {
    throw Exception('Email verification service unavailable (HTTP $status). Please retry later.');
  }
  if (action == 'verify' && status >= 400 && status < 500) {
    final details = "${errorCode ?? ''} ${reason ?? ''}"
        .toLowerCase().replaceAll(RegExp(r'[_-]+'), ' ');
    final expired = RegExp(r'\b(?:otp|code) (?:has |is )?expired\b|\bexpired (?:otp|code)\b').hasMatch(details);
    final wrong = RegExp(r'\b(?:invalid|wrong|incorrect) (?:verification |email )?(?:otp|code)\b|\b(?:otp|code) (?:is )?(?:incorrect|invalid|wrong|mismatch|does not match)\b').hasMatch(details);
    if (expired && !wrong) throw Exception('OTP Expired');
    if (wrong && !expired) throw Exception('Wrong OTP');
  }
  throw Exception(reason ?? 'Email verification failed (HTTP $status). Please retry.');
}
Future<Map<String,dynamic>> _resetOtpRequest(Map<String,dynamic> body) async {
  final response=await http.post(Uri.parse('https://us-central1-my-local-buddy.cloudfunctions.net/passwordResetOtp'),headers:{'Content-Type':'application/json'},body:jsonEncode(body)).timeout(const Duration(seconds:35));
  if(response.statusCode>=500)throw Exception('Email verification service unavailable. Please retry later.');
  if(response.statusCode==429)throw Exception('Too many requests. Please wait before trying again.');
  Map<String,dynamic> data;
  try {
    data=jsonDecode(response.body) as Map<String,dynamic>;
  } on FormatException {
    throw Exception('Password reset unavailable. Please try again.');
  }
  if(response.statusCode!=200)throw Exception(data['message']??'Request failed.');
  return data;
}
Widget _inlineOtp(TextEditingController controller, VoidCallback changed, bool busy, {String? error, bool reset=false}) => Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  Text(reset ? 'If your email is verified and has a password, check your inbox or spam for the code. Signup incomplete? Log in with your signup password to finish verification.' : 'Enter the 6-digit code sent to your email.',style:const TextStyle(color:brand,fontSize:12)),const SizedBox(height:10),
  Stack(children:[Row(children:[for(int i=0;i<6;i++) Expanded(child:Container(height:48,margin:EdgeInsets.only(right:i==5?0:5),alignment:Alignment.center,decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(9),border:Border.all(color:error!=null?const Color(0xFFC62828):controller.text.length==i?gold:const Color(0xFFD9DFE4))),child:Text(controller.text.length>i?controller.text[i]:'–',style:const TextStyle(fontSize:20,color:brand,fontWeight:FontWeight.bold))))]),
  Positioned.fill(child:TextField(controller:controller,enabled:!busy,keyboardType:TextInputType.number,autofillHints:const [AutofillHints.oneTimeCode],inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],style:const TextStyle(color:Colors.transparent),cursorColor:Colors.transparent,decoration:const InputDecoration(border:InputBorder.none,enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,fillColor:Colors.transparent,filled:true),onChanged:(_)=>changed()))]),
  if (error != null)
    Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Row(children: [
          const Icon(Icons.error_outline, color: Color(0xFFC62828), size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(error, style: const TextStyle(
            color: Color(0xFFC62828), fontWeight: FontWeight.w600, fontSize: 14))),
        ]),
      ),
    ),
]);

Future<String?> _askEmailOtp(BuildContext context) async {
  String code='';
  return showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(title:const Text('Verify email'),content:TextField(autofocus:true,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],decoration:const InputDecoration(labelText:'6-digit email code'),onChanged:(v)=>refresh(()=>code=v)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:code.length==6?()=>Navigator.pop(ctx,code):null,child:const Text('Verify OTP'))])));
}


// Identical approved golden pin/chat artwork across the Flutter screens.
class LocalbyMark extends StatelessWidget {
  const LocalbyMark({super.key, this.size = 34});
  final double size;
  @override Widget build(BuildContext context) => SizedBox.square(dimension:size, child: Image.asset('assets/localby_mark.png', fit: BoxFit.contain));
}
// Keep the logo and its tagline on the original Material platform typeface.
final _brandTypeface = ThemeData(useMaterial3: true).textTheme.bodyMedium?.fontFamily;

class LocalbyBrand extends StatelessWidget {
  const LocalbyBrand({super.key, this.feed = false});
  final bool feed;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize:MainAxisSize.min,children:[
    LocalbyMark(size:feed ? 40 : 34),
    const SizedBox(width:8),
    Flexible(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      FittedBox(fit:BoxFit.scaleDown,child:Text.rich(
        const TextSpan(text:'Local',children:[TextSpan(text:'by',style:TextStyle(color:gold))]),
        style:TextStyle(fontFamily:_brandTypeface,color:Colors.white,fontSize:24,
          height:1.25,fontWeight:FontWeight.w700,letterSpacing:0))),
      FittedBox(fit:BoxFit.scaleDown,child:Text(tagline,maxLines:1,
        style:TextStyle(fontFamily:feed ? PostTypeStyle.family : _brandTypeface,
          color:feed ? Colors.white : _homeLight,fontSize:12,height:1.25,letterSpacing:0,fontWeight:FontWeight.w500))),
    ])),
  ]);
}
const _authCream = Color(0xFFFAF7F2);
const _authNavy = Color(0xFF03182E);

class _AuthCurvePainter extends CustomPainter {
  const _AuthCurvePainter({required this.footer});
  final bool footer;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path();
    if (footer) {
      path.moveTo(0, h * .48);
      path.cubicTo(w * .30, h * .92, w * .65, h * .08, w, h * .18);
      path.lineTo(w, h); path.lineTo(0, h);
    } else {
      path.moveTo(0, 0); path.lineTo(w, 0); path.lineTo(w, h * .30);
      path.quadraticBezierTo(w * .48, h * 1.48, 0, h * .46);
    }
    path.close();
    final rect = Offset.zero & size;
    final gradient = footer
        ? const LinearGradient(
            colors: [Color(0xFF031B35), brand, Color(0xFF163C60)],
            begin: Alignment.topLeft, end: Alignment.bottomRight)
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_authNavy, Color(0xFF042039), Color(0xFF062745)],
            stops: [0, 0.55, 1],
          );
    canvas.drawPath(path, Paint()..shader = gradient.createShader(rect));
    final edge = Path();
    if (footer) {
      edge.moveTo(0, h * .48);
      edge.cubicTo(w * .30, h * .92, w * .65, h * .08, w, h * .18);
    } else {
      edge.moveTo(w, h * .30);
      edge.quadraticBezierTo(w * .48, h * 1.48, 0, h * .46);
    }
    canvas.drawPath(edge, Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 2.2);
  }
  @override bool shouldRepaint(covariant _AuthCurvePainter oldDelegate) => oldDelegate.footer != footer;
}

Widget authHeader() => DefaultTextStyle.merge(
  style: TextStyle(fontFamily: _brandTypeface),
  child: const ColoredBox(color: _authCream, child: Column(children: [
  ColoredBox(color: _authNavy, child: SizedBox(width: double.infinity, child: Padding(
    padding: EdgeInsets.fromLTRB(24, 22, 24, 6), child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        LocalbyMark(size: 48), SizedBox(width: 9), Flexible(child: Text.rich(
          TextSpan(text: 'Local', children: [TextSpan(text: 'by', style: TextStyle(color: gold))]),
          maxLines: 1, style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: -1.1))),
      ]),
      SizedBox(height: 4), Text(tagline, textAlign: TextAlign.center,
        style: TextStyle(color: Color(0xFFE3EDF7), fontSize: 14, fontWeight: FontWeight.w500)),
    ])),
  )),
  SizedBox(width: double.infinity, height: 53, child: CustomPaint(painter: _AuthCurvePainter(footer: false))),
])));
Widget _authFooter() => const SizedBox(width: double.infinity, height: 62,
  child: CustomPaint(painter: _AuthCurvePainter(footer: true)));

/// Fill the viewport on tall devices and scroll on small devices or when the keyboard opens.
Widget _authShell({required Widget content}) => AnnotatedRegion<SystemUiOverlayStyle>(
  value: SystemUiOverlayStyle.light.copyWith(statusBarColor: _authNavy, systemNavigationBarColor: _authNavy),
  child: SafeArea(bottom: false, child: ColoredBox(color: _authCream,
    child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          authHeader(),
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: content)),
          _authFooter(),
        ]),
      ),
    )),
  )),
);

ButtonStyle authButton() => FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white,
  minimumSize: const Size(0, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800));
const _incorrectEmail = 'Incorrect email ID. Please enter a valid email.';
bool validAccountEmail(String value) {
  final email = value.trim().toLowerCase();
  if (email.length > 254 || !RegExp(r"^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,63}$").hasMatch(email)) return false;
  final parts = email.split('@');
  if (parts.first.length > 64 || parts.first.startsWith('.') || parts.first.endsWith('.') || parts.first.contains('..')) return false;
  final domain = parts.last;
  const typoDomains = {'gail.com','gail.coi','gmial.com','gmal.com','gmai.com','gmail.co','gmail.coi','gmail.con','gmail.comm','gmail.cm','gmail.om','gmail.cmo','gmaill.com','gnail.com','yaho.com','outlok.com','hotmal.com'};
  return !typoDomains.contains(domain) && !domain.endsWith('.coi') && !domain.endsWith('.con');
}
const _pendingRegistrationName = '__localby_pending_registration_v1__';
final _creatingAccount=ValueNotifier<bool>(false);
final _checkingVerification=ValueNotifier<bool>(false);
final _verifySentAt=<String,DateTime>{};
class _LocalbyStartup extends StatelessWidget {
  const _LocalbyStartup();

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: _feedTop, systemNavigationBarColor: _feedTop,
    ),
    child: const Scaffold(
      backgroundColor: _feedTop,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.06, -0.32),
            radius: 0.91,
            colors: [Color(0xFF294664), Color(0xFF071322), _feedTop, Color(0xFF020610)],
            stops: [0, 0.42, 0.78, 1],
          ),
        ),
        child: Stack(fit: StackFit.expand, children: [
          Center(child: LocalbyMark(size: 152)),
          Align(
            alignment: Alignment(0, 0.73),
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(color: gold, strokeWidth: 2),
            ),
          ),
        ]),
      ),
    ),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override Widget build(BuildContext context)=>StreamBuilder<User?>(
    stream:FirebaseAuth.instance.userChanges(),builder:(context,snapshot){
      if(snapshot.hasError)return Scaffold(body:Center(child:Text(errorText(snapshot.error!))));
      if(snapshot.connectionState==ConnectionState.waiting)return const _LocalbyStartup();
      return ValueListenableBuilder<bool>(valueListenable:_creatingAccount,builder:(context,creating,_){
        final user=snapshot.data;
        if(creating||user==null||user.displayName==_pendingRegistrationName)return AuthPage(initialUser:user);
        return ValueListenableBuilder<bool>(valueListenable:_checkingVerification,builder:(context,checking,_){
          if(checking||!user.emailVerified)return VerifyPage(key:ValueKey(user.uid),user:user);
          return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
            stream: FirebaseFirestore.instance.collection('localby_suspensions').doc(user.uid).snapshots(),
            builder:(context,status){
              if(status.hasError)return Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('Unable to verify account access.'),TextButton(onPressed:()=>FirebaseAuth.instance.signOut(),child:const Text('Sign out'))])));
              if(!status.hasData)return const _LocalbyStartup();
              if(status.data!.data()?['active']==true)return Scaffold(body:SafeArea(child:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.lock_outline,size:48),const Text('Account suspended',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),Text('${status.data!.data()?['reason']??''}',textAlign:TextAlign.center),TextButton(onPressed:()=>FirebaseAuth.instance.signOut(),child:const Text('Sign out'))])))));
              return _LocalbyShell(key:ValueKey(user.uid),user:user);
            });
        });
      });
    });
}
// Reveal only for the lifetime of a single press, including cancelled gestures.
class _HoldEye extends StatefulWidget {
  const _HoldEye(this.visible,this.change);
  final bool visible;
  final ValueChanged<bool> change;
  @override State<_HoldEye> createState()=>_HoldEyeState();
}
class _HoldEyeState extends State<_HoldEye> with WidgetsBindingObserver {
  int? pointer;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  void hide(){
    if(pointer==null)return;
    pointer=null;
    widget.change(false);
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state!=AppLifecycleState.resumed)hide();
  }
  @override Widget build(BuildContext context)=>Semantics(label:'Hold to show password',button:true,
    child:Listener(behavior:HitTestBehavior.opaque,
      onPointerDown:(event){
        if(pointer!=null)return;
        pointer=event.pointer;
        widget.change(true);
      },
      onPointerMove:(event){
        if(event.pointer==pointer && !(Offset.zero & const Size(48,48)).contains(event.localPosition))hide();
      },
      onPointerUp:(event){if(event.pointer==pointer)hide();},
      onPointerCancel:(event){if(event.pointer==pointer)hide();},
      child:SizedBox.square(dimension:48,child:Icon(widget.visible?Icons.visibility:Icons.visibility_off_outlined))));
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key,this.initialUser});
  final User? initialUser;
  @override State<AuthPage> createState()=>_AuthPageState();
}
class _AuthPageState extends State<AuthPage> with WidgetsBindingObserver {
  final email=TextEditingController(),password=TextEditingController(),name=TextEditingController(),confirm=TextEditingController();
  final form=GlobalKey<FormState>();
  final otp = TextEditingController();
  final lastName = TextEditingController();
  static final _nameLetters = FilteringTextInputFormatter.allow(
    RegExp(r'[\p{L}\p{M}]+', unicode: true),
  );
  String get fullName => clean('${name.text} ${lastName.text}');
  String? validateName() {
    if (clean(lastName.text).isEmpty) return 'Enter your last name';
    if (titleName(fullName).length > 60) return 'Use up to 60 characters for your full name.';
    if (containsAbuse(titleName(fullName))) return 'Please use a respectful name.';
    return null;
  }
  String? signupGender;
  bool signup=false,busy=false,showPassword=false,showConfirm=false,agreed=false,verifiedEmail=false;
  User? pendingUser;
  String? verificationStatus;
  bool otpSent = false;
  bool emailChecked = false;
  String? get emailIssue => emailChecked && !validAccountEmail(email.text) || verificationStatus == _incorrectEmail ? _incorrectEmail : null;
  String? get otpError => verificationStatus == 'Wrong OTP' ||
      verificationStatus == 'OTP Expired' ? verificationStatus : null;
  String? loginError;
  Timer? cooldown;
  bool validateLive=false;
  bool resumeAvailable=false;
  bool get pending => pendingUser != null;
  int get remaining {
    final sent=_verifySentAt[pendingUser?.uid];
    if(sent==null)return 0;
    final seconds=60-DateTime.now().difference(sent).inSeconds;
    return seconds>0?seconds:0;
  }
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // AuthGate supplies the session; rendering the signed-out form needs no Firebase call.
    final user=widget.initialUser;
    if(user!=null&&user.displayName==_pendingRegistrationName){
      pendingUser=user; signup=true; otpSent=validAccountEmail(user.email??''); email.text=user.email??''; verifiedEmail=user.emailVerified;
      verificationStatus=verifiedEmail?'Email verified. Complete your details.':'Enter the code from your email or request a new OTP.';
    }
    // The resend countdown never controls input visibility or focus.
    cooldown = Timer.periodic(const Duration(seconds: 1), (_) {
      final uid = pendingUser?.uid;
      if (!mounted || uid == null || !_verifySentAt.containsKey(uid)) return;
      if (remaining == 0 || verifiedEmail) _verifySentAt.remove(uid);
      setState(() {});
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && pending && !verifiedEmail && !busy) {
      unawaited(checkEmail(silent: true));
    }
  }
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);cooldown?.cancel();email.dispose();password.dispose();name.dispose();lastName.dispose();confirm.dispose();otp.dispose();super.dispose();}
  Future<void> toggle() async {
    if(busy)return;
    if(pending){
      setState(()=>busy=true);
      try{await FirebaseAuth.instance.signOut();}catch(e){if(mounted)message(context,errorText(e));return;}finally{if(mounted)setState(()=>busy=false);}
    }
    if(!mounted)return;
    setState((){signup=!signup;validateLive=false;resumeAvailable=false;otpSent=false;emailChecked=false;signupGender=null;otp.clear();loginError=null;pendingUser=null;verifiedEmail=false;verificationStatus=null;password.clear();confirm.clear();showPassword=false;showConfirm=false;agreed=false;});form.currentState?.reset();
  }
  Future<void> requestVerification() async {
    if(!signup||busy||verifiedEmail||remaining>0)return;
    setState(() {emailChecked=true;validateLive=true;resumeAvailable=false;});
    if (!validAccountEmail(email.text)) { setState(() { otpSent = false; verificationStatus = _incorrectEmail; }); return; }
    // Verify is independent of the terms checkbox. Only validate account inputs.
    if(!pending&&!(form.currentState?.validate()??false))return;
    FocusScope.of(context).unfocus();
    setState(() { busy = sendingCode = true; verificationStatus = null; });
    _creatingAccount.value=true;
    try{
      if(!pending){
        showPassword=false;showConfirm=false;
        final credential=await FirebaseAuth.instance.createUserWithEmailAndPassword(email:email.text.trim(),password:password.text);
        final user=credential.user!;
        pendingUser=user;
        await user.updateDisplayName(_pendingRegistrationName);
        // Keep the masked password fields until registration is completed.
      }
      final user=FirebaseAuth.instance.currentUser;
      if(user==null||user.uid!=pendingUser?.uid)throw Exception('Please sign in again.');
      // Retry the pending marker if the initial write failed.
      if(user.displayName!=_pendingRegistrationName)await user.updateDisplayName(_pendingRegistrationName);
      final alreadyVerified = await _emailOtpRequest(user,'send');
      if (alreadyVerified) {
        await user.reload();
        final fresh=FirebaseAuth.instance.currentUser;
        if(fresh==null || fresh.uid!=user.uid || !fresh.emailVerified) throw Exception('Please log in again.');
        await fresh.getIdToken(true);
        if(mounted) {
          setState((){
          pendingUser=fresh;
          verifiedEmail=true;
          otp.clear();
          verificationStatus='Email verified. Complete your details.';
        });
        }
        return;
      }
      _verifySentAt[user.uid]=DateTime.now();
      if(mounted)setState((){otpSent=true;otp.clear();verificationStatus='OTP sent. Check your inbox or spam folder.';});
    }catch(e){
      if(mounted) {
        setState((){
        resumeAvailable=e is FirebaseAuthException && e.code=='email-already-in-use';
        verificationStatus=resumeAvailable
          ? 'This email is registered. Log in to continue or finish verification.'
          : errorText(e);
      });
      }
    }
    finally{if(mounted)setState(() { busy = sendingCode = false; });_creatingAccount.value=false;}
  }
  bool sendingCode = false;
  bool verifyingCode = false;
  bool submitting = false;
  bool refreshingEmail = false;
  Future<void> checkEmail({bool silent = false}) async {
    final account = pendingUser;
    if (busy || account == null || verifiedEmail) return;
    if (silent && refreshingEmail) return;
    if (!silent && otp.text.length != 6) return;
    if (silent) {
      refreshingEmail = true;
    } else {
      FocusScope.of(context).unfocus();
      setState(() { busy = verifyingCode = true; verificationStatus = null; });
    }
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != account.uid) throw Exception('Please sign in again.');
      if (!silent) await _emailOtpRequest(user, 'verify', otp.text);
      await user.reload();
      final fresh = FirebaseAuth.instance.currentUser;
      if (fresh == null || fresh.uid != account.uid) throw Exception('Please sign in again.');
      if (fresh.emailVerified) await fresh.getIdToken(true);
      if (!mounted || pendingUser?.uid != account.uid || (silent && busy)) return;
      if (!fresh.emailVerified) {
        if (!silent) setState(() => verificationStatus = 'Verification pending. Try again or request a new OTP.');
        return;
      }
      _verifySentAt.remove(account.uid);
      setState(() {
        pendingUser = fresh;
        verifiedEmail = true;
        otp.clear();
        verificationStatus = 'Email verified. Complete your details and accept the terms.';
      });
    } catch (e) {
      if (mounted && !silent) setState(() => verificationStatus = errorText(e));
    } finally {
      if (silent) {
        refreshingEmail = false;
      } else if (mounted) {
        setState(() { busy = verifyingCode = false; });
      }
    }
  }
  Future<void> submit() async {
    if(busy)return;
    if(signup&&(!verifiedEmail||!agreed||!pending))return;
    setState(()=>validateLive=true);
    if(!(form.currentState?.validate()??false))return;
    FocusScope.of(context).unfocus();
    setState((){busy=submitting=true;loginError=null;});
    if(signup)_creatingAccount.value=true;
    try{
      if(signup){
        final user=FirebaseAuth.instance.currentUser;
        if(user==null||user.uid!=pendingUser?.uid)throw Exception('Please sign in again.');
        await user.reload();
        final fresh=FirebaseAuth.instance.currentUser;
        if(fresh==null||fresh.uid!=user.uid||!fresh.emailVerified)throw Exception('Verify your email first.');
        await fresh.updatePassword(password.text);
        await fresh.getIdToken(true);
        final display = titleName(fullName);
        final gender = signupGender!;
        final batch = communityDb.batch();
        batch.set(profileRef(fresh.uid), {'name':display,'avatar':0,'bio':''});
        batch.set(_displayNameRef(fresh.uid), {'name':display,'avatar':0});
        batch.set(genderDocument(fresh.uid), {'gender':gender,'showGender':true});
        batch.set(publicMember(fresh.uid), memberFields(
          name:display,avatar:0,gender:gender,showGender:true,
          profileCity:'',bio:'',visible:true));
        await batch.commit();
        // Clear the persistent pending marker only after explicit consent and setup.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('lucalby_${fresh.uid}_welcome_pending', true);
        await fresh.updateDisplayName(titleName(fullName));
        password.clear();confirm.clear();
      }else{final credential=await FirebaseAuth.instance.signInWithEmailAndPassword(email:email.text.trim(),password:password.text);final user=credential.user;if(mounted&&user!=null&&user.displayName==_pendingRegistrationName){setState((){signup=true;pendingUser=user;verifiedEmail=user.emailVerified;otpSent=!verifiedEmail;
        validateLive=false;resumeAvailable=false;showPassword=false;showConfirm=false;agreed=false;password.clear();confirm.clear();verificationStatus=verifiedEmail?'Email verified. Complete your details.':'Enter the code from your email or request a new OTP.';});}}
    }catch(e){if(mounted){if(signup){message(context,errorText(e));}else{final code=e is FirebaseAuthException?e.code:'';setState(()=>loginError=switch(code){'invalid-credential'||'wrong-password'||'user-not-found'||'invalid-email'||'invalid-login-credentials'||'INVALID_LOGIN_CREDENTIALS'=>'Incorrect email or password. Please try again.','network-request-failed'=>'Check your internet connection and try again.','too-many-requests'=>'Too many attempts. Please try again later.','user-disabled'=>'Unable to sign in. Please contact support.',_=>'Unable to log in. Please try again.'});}}}
    finally{if(mounted)setState(() { busy = submitting = false; });if(signup)_creatingAccount.value=false;}
  }
  void policy(String title,String body)=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:SingleChildScrollView(child:Text(body)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]));
  Widget passField({required bool confirmation})=>TextFormField(controller:confirmation?confirm:password,onChanged:(_){if(!signup&&loginError!=null)setState(()=>loginError=null);},enabled:!busy,obscureText:confirmation?!showConfirm:!showPassword,autocorrect:false,enableSuggestions:false,autofillHints:confirmation?null:[signup?AutofillHints.newPassword:AutofillHints.password],decoration:InputDecoration(labelText:confirmation?'Confirm password':signup?'Create password':'Password',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:_HoldEye(confirmation?showConfirm:showPassword,(value)=>setState((){if(confirmation){showConfirm=value;}else{showPassword=value;}}))),validator:(v){if(confirmation)return v!=password.text?'Passwords do not match':null;if((v??'').length<(signup?8:1))return signup?'Use at least 8 characters':'Enter your password';if(signup&&(v??'').length>128)return 'Use no more than 128 characters';return null;});
  Widget emailField()=>TextFormField(controller:email,onChanged:(_){setState(() { loginError=null; resumeAvailable=false; verificationStatus=null; otpSent=false; });},enabled:!busy,readOnly:pending,keyboardType:TextInputType.emailAddress,autofillHints:const [AutofillHints.email],autocorrect:false,decoration:InputDecoration(labelText:signup?'Email for verification':'Email',errorText:signup?emailIssue:null,errorMaxLines:2,prefixIcon:const Icon(Icons.mail_outline),suffixIcon:signup?Padding(padding:const EdgeInsets.all(5),child:TextButton(style:TextButton.styleFrom(foregroundColor:amberInk,side:const BorderSide(color:gold)),onPressed:busy||verifiedEmail||remaining>0?null:requestVerification,child:Text(sendingCode?'Sending…':verifiedEmail?'Verified':remaining>0?'${remaining}s':pending?'Resend OTP':'Send OTP',style:TextStyle(color:verifiedEmail?Colors.green:null)))):null),validator:(v)=>validAccountEmail((v??'').trim())?null:_incorrectEmail);
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: _authNavy,
    body: _authShell(content: Padding(padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
      child: Form(key: form, autovalidateMode:validateLive ? AutovalidateMode.always : AutovalidateMode.disabled, child: AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(signup ? 'Create your account' : 'Welcome back', textAlign: TextAlign.center,
      style: const TextStyle(color: brand, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -.6)),
    const SizedBox(height: 9), Center(child: Container(width: 42, height: 3,
      decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(4)))),
    const SizedBox(height: 12), Text(signup ? 'Set up your Localby account in a few steps.' : 'Log in to your Localby account',
      textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF59616A), fontSize: 14)),
    const SizedBox(height: 27),
    if(signup)...[
      TextFormField(
        key: const ValueKey('signup-first-name'),
        controller: name, enabled: !busy,
        inputFormatters: [_nameLetters],
        maxLength: 10,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.givenName],
        decoration: const InputDecoration(counterText: '', labelText: 'First name', prefixIcon: Icon(Icons.person_outline)),
        validator: (v) => clean(v ?? '').isEmpty ? 'Enter your first name' : null,
      ),
      const SizedBox(height: 10),
      TextFormField(
        key: const ValueKey('signup-last-name'),
        controller: lastName, enabled: !busy,
        inputFormatters: [_nameLetters],
        maxLength: 10,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.familyName],
        decoration: const InputDecoration(counterText: '', labelText: 'Last name', prefixIcon: Icon(Icons.person_outline)),
        validator: (_) => validateName(),
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        key: const ValueKey('signup-gender'),
        initialValue: signupGender,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Gender', helperText: 'Visible to other members', prefixIcon: Icon(Icons.people_outline),
        ),
        items: const [
          DropdownMenuItem(value: 'Male', child: Text('Male')),
          DropdownMenuItem(value: 'Female', child: Text('Female')),
        ],
        onChanged: busy ? null : (value) => setState(() => signupGender = value),
        validator: (value) => value == null ? 'Select your gender' : null,
      ),
      if(!pending||verifiedEmail)...[const SizedBox(height:10),passField(confirmation:false),const Padding(padding:EdgeInsets.symmetric(vertical:8),child:Text('Create a new Localby password (8+ characters). Do not enter your email password.',style:TextStyle(fontSize:12))),passField(confirmation:true)],const SizedBox(height:10),emailField(),
      if(pending && !verifiedEmail && (otpSent || remaining>0)) Container(margin:const EdgeInsets.only(top:12),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        _inlineOtp(otp, () => setState(() => verificationStatus = null), busy,
          error: otpError),
        const SizedBox(height: 12),
        FilledButton(
          style: authButton(),
          onPressed: busy || otp.text.length != 6 ? null : () => checkEmail(),
          child: Text(verifyingCode ? 'Verifying…' : 'Verify OTP'),
        ),
      ])),
      if(pending && !verifiedEmail) TextButton(onPressed:busy?null:() async { setState(()=>busy=true); try { await FirebaseAuth.instance.signOut(); if(mounted)setState((){pendingUser=null;otpSent=false;emailChecked=false;verificationStatus=null;otp.clear();}); } catch(e){if(mounted)setState(()=>verificationStatus=errorText(e));} finally{if(mounted)setState(()=>busy=false);} },child:const Text('Change email')),
      if(resumeAvailable && !pending) TextButton(
        onPressed:busy?null:()async{
          final mail=email.text.trim();
          await toggle();
          if(mounted)email.text=mail;
        },child:const Text('Log in to continue')),
      if(verificationStatus!=null && otpError == null && emailIssue == null) Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(verificationStatus!,style:TextStyle(color:verifiedEmail||verificationStatus!.startsWith('OTP sent.')?Colors.green:const Color(0xFFC62828),fontSize:12))),
      const SizedBox(height:8),Row(crossAxisAlignment:CrossAxisAlignment.center,children:[Checkbox(value:agreed,onChanged:busy||!verifiedEmail?null:(v)=>setState(()=>agreed=v??false)),Expanded(child:Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[const Text('I agree to the '),InkWell(onTap:()=>communityOpen(context,const LegalPolicyDetail(index:1)),child:const Text('Terms & Conditions',style:TextStyle(color:amberInk,decoration:TextDecoration.underline))),const Text(' and '),InkWell(onTap:()=>communityOpen(context,const LegalPolicyDetail(index:0)),child:const Text('Privacy Policy',style:TextStyle(color:amberInk,decoration:TextDecoration.underline))),const Text('.')]))]),
    ]else...[emailField(),const SizedBox(height:12),passField(confirmation:false)],
    if(!signup&&loginError!=null) Padding(padding:const EdgeInsets.only(top:12),child:Semantics(liveRegion:true,child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFFFFF2F2),border:Border.all(color:const Color(0xFFF0CDCD)),borderRadius:BorderRadius.circular(10)),child:Row(children:[const Icon(Icons.error_outline,color:Color(0xFFB04444),size:20),const SizedBox(width:8),Expanded(child:Text(loginError!,style:const TextStyle(color:Color(0xFF9E3535),fontSize:13)))])))),
    const SizedBox(height:20),FilledButton(style:authButton(),onPressed:busy||(signup&&(!verifiedEmail||!agreed||!pending))?null:submit,child:Text(submitting ? (signup ? 'Creating account…' : 'Logging in…') : signup ? 'Create Account' : 'Log in')),
    
    const SizedBox(height: 9),
    TextButton(onPressed: busy ? null : toggle, child: signup
      ? const Text('Already registered? Log in', style: TextStyle(color: brand, fontWeight: FontWeight.w600))
      : const Text.rich(TextSpan(text: 'New here? ', style: TextStyle(color: brand), children: [
          TextSpan(text: 'Create an account', style: TextStyle(color: amberInk, fontWeight: FontWeight.w800)),
        ]))),
    if (!signup) TextButton(onPressed: busy ? null : () => Navigator.push<void>(context,
      MaterialPageRoute(builder: (_) => ResetPasswordPage(initialEmail: email.text.trim()))),
      child: const Text('Forgot password?', style: TextStyle(color: Color(0xFF59616A), decoration: TextDecoration.underline))),
  ]))))),
  );
}
class VerifyPage extends StatefulWidget {
  const VerifyPage({super.key,required this.user});
  final User user;
  @override State<VerifyPage> createState()=>_VerifyPageState();
}
class _VerifyPageState extends State<VerifyPage> {
  bool busy=false;
  Timer? timer;
  String? status;
  int get remaining {final sent=_verifySentAt[widget.user.uid];if(sent==null)return 0;final seconds=60-DateTime.now().difference(sent).inSeconds;return seconds>0?seconds:0;}
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_verifySentAt.containsKey(widget.user.uid)) return;
      if (remaining == 0) _verifySentAt.remove(widget.user.uid);
      setState(() {});
    });
  }
  @override
  void dispose() { timer?.cancel(); super.dispose(); }
  Future<void> verify({required bool resend}) async {
    if(busy||(resend&&remaining>0))return;
    setState((){busy=true;status=null;});
    _checkingVerification.value=true;
    try{
      final user=FirebaseAuth.instance.currentUser;
      if(user==null||user.uid!=widget.user.uid)throw Exception('Please sign in again.');
      if(resend && !await _emailOtpRequest(user,'send')){_verifySentAt[user.uid]=DateTime.now();if(mounted)setState(()=>status='Verification email requested. Check Inbox and Spam.');}
      else{await user.reload();final fresh=FirebaseAuth.instance.currentUser;if(fresh==null||!fresh.emailVerified){if(mounted)setState(()=>status='Email not verified yet. Enter your OTP.');}else{await fresh.getIdToken(true);}}
    }catch(e){if(mounted)setState(()=>status=errorText(e));}
    finally{if(mounted)setState(()=>busy=false);_checkingVerification.value=false;}
  }
  @override Widget build(BuildContext context)=>Scaffold(backgroundColor:const Color(0xFF031B35),body:AnnotatedRegion<SystemUiOverlayStyle>(value:SystemUiOverlayStyle.light.copyWith(statusBarColor:const Color(0xFF031B35)),child:SafeArea(bottom:false,child:ColoredBox(color:canvas,child:SingleChildScrollView(child:Column(children:[authHeader(),Padding(padding:const EdgeInsets.all(24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const SizedBox(height:20),const Center(child:CircleAvatar(radius:48,backgroundColor:Color(0xFFFFE9B2),child:Icon(Icons.mark_email_unread_outlined,color:brand,size:48))),const SizedBox(height:20),const Text('Verify your email',textAlign:TextAlign.center,style:TextStyle(fontSize:27,fontWeight:FontWeight.w800,color:brand)),const SizedBox(height:12),const Text('Request a six-digit code and enter it here.',textAlign:TextAlign.center),const SizedBox(height:12),Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xFFFFF3DB),borderRadius:BorderRadius.circular(14)),child:Text(widget.user.email??'',textAlign:TextAlign.center,style:const TextStyle(color:brand,fontWeight:FontWeight.bold))),const SizedBox(height:16),const Text('Check Inbox and Spam. If no code arrived, request a new verification email.',textAlign:TextAlign.center),const SizedBox(height:20),const Text('Enter your OTP below to verify your email.',textAlign:TextAlign.center),const SizedBox(height:10),OutlinedButton.icon(onPressed:busy||remaining>0?null:()=>verify(resend:true),icon:const Icon(Icons.mail_outline),label:Text(remaining>0?'Resend in ${remaining}s':'Send / resend OTP')),OutlinedButton(onPressed:busy?null:()async{final code=await _askEmailOtp(context);if(code==null||!mounted)return;setState(()=>busy=true);try{await _emailOtpRequest(widget.user,'verify',code);}catch(e){if(mounted)setState(()=>status=errorText(e));return;}finally{if(mounted)setState(()=>busy=false);}await verify(resend:false);},child:const Text('Enter verification OTP')),if(busy)const LinearProgressIndicator(),if(status!=null)Padding(padding:const EdgeInsets.all(10),child:Text(status!,textAlign:TextAlign.center)),TextButton(onPressed:busy?null:()async{await FirebaseAuth.instance.signOut();},child:const Text('Back to Login')),const SizedBox(height:14),const Text('Why verify email? It confirms that you control the email address used for your Localby account.',style:TextStyle(fontSize:13,color:Colors.black54)),
  ]))]))))));
}
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key,required this.initialEmail,this.fromAccount=false});
  final String initialEmail;
  final bool fromAccount;
  @override State<ResetPasswordPage> createState()=>_ResetPasswordPageState();
}
class _ResetPasswordPageState extends State<ResetPasswordPage>{
  late final email=TextEditingController(text:widget.initialEmail);
  final otp=TextEditingController(),password=TextEditingController(),confirm=TextEditingController();
  bool busy=false,sent=false,done=false,show=false,showAgain=false; int remaining=0; Timer? timer; String? status,token;
  @override void dispose(){timer?.cancel();email.dispose();otp.dispose();password.dispose();confirm.dispose();super.dispose();}
  void changeEmail(){
    if(busy)return;
    timer?.cancel();timer=null;
    setState((){remaining=0;show=false;showAgain=false;sent=false;token=null;status=null;otp.clear();password.clear();confirm.clear();});
  }
  Future<void> run(String action)async{
    if(busy)return;
    final mail=email.text.trim();if(!validAccountEmail(mail)){setState(()=>status=_incorrectEmail);return;}
    if(action=='reset'&&(password.text.length<8||password.text.length>128||password.text!=confirm.text)){setState(()=>status='Use 8–128 characters and matching passwords.');return;}
    FocusScope.of(context).unfocus();setState((){busy=true;status=null;});
    try{final result=await _resetOtpRequest({'action':action,'email':mail,if(action=='verify')'code':otp.text,if(action=='reset')...{'token':token,'password':password.text}});if(!mounted)return;
      if(action=='send'){if(result['sent']!=true)throw Exception('OTP could not be confirmed. Please retry.');setState((){sent=true;remaining=60;otp.clear();});timer?.cancel();timer=Timer.periodic(const Duration(seconds:1),(t){if(!mounted){t.cancel();return;}setState(()=>remaining--);if(remaining<=0)t.cancel();});}
      if(action=='verify'){timer?.cancel();timer=null;setState((){token=result['token'] as String;remaining=0;});otp.clear();}
      if(action=='reset'){password.clear();confirm.clear();setState((){done=true;token=null;});}
    }catch(e){if(mounted)setState(()=>status=errorText(e));}finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(backgroundColor:_authNavy,appBar:AppBar(title:const Text('Reset Password')),body:_authShell(content:Padding(padding:const EdgeInsets.all(24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Center(child:CircleAvatar(radius:40,backgroundColor:const Color(0xFFFFE9B2),child:Icon(done?Icons.check_circle_outline:Icons.lock_reset,color:brand,size:42))),const SizedBox(height:20),Text(done?'Password changed':token!=null?'Create a new password':'Forgot your password?',textAlign:TextAlign.center,style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold,color:brand)),const SizedBox(height:12),
    if(done)const Text('Your password has been reset. Log in with your new password.',textAlign:TextAlign.center),
    if(!done&&token==null)...[const Text('Enter the email used for your Localby account.',textAlign:TextAlign.center),const SizedBox(height:20),TextField(controller:email,readOnly:sent,enabled:!busy,onChanged:(_)=>setState(()=>status=null),keyboardType:TextInputType.emailAddress,decoration:InputDecoration(labelText:'Email address',errorText:status==_incorrectEmail?status:null,errorMaxLines:2,prefixIcon:const Icon(Icons.mail_outline),suffixIcon:TextButton(onPressed:busy||remaining>0?null:()=>run('send'),child:Text(remaining>0?'${remaining}s':sent?'Resend OTP':'Send OTP')))),
    if(sent)...[const SizedBox(height:14),_inlineOtp(otp,()=>setState((){}),busy,reset:true),const SizedBox(height:14),FilledButton(style:authButton(),onPressed:busy||otp.text.length!=6?null:()=>run('verify'),child:const Text('Verify OTP')),TextButton(onPressed:busy?null:changeEmail,child:const Text('Change email'))]],
    if(!done&&token!=null)...[TextField(controller:password,obscureText:!show,autocorrect:false,enableSuggestions:false,onChanged:(_){if(status!=null)setState(()=>status=null);},enabled:!busy,decoration:InputDecoration(labelText:'New password',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:_HoldEye(show,(v)=>setState(()=>show=v)))),const SizedBox(height:12),TextField(controller:confirm,obscureText:!showAgain,autocorrect:false,enableSuggestions:false,onChanged:(_){if(status!=null)setState(()=>status=null);},enabled:!busy,decoration:InputDecoration(labelText:'Confirm new password',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:_HoldEye(showAgain,(v)=>setState(()=>showAgain=v)))),const SizedBox(height:16),FilledButton(style:authButton(),onPressed:busy?null:()=>run('reset'),child:const Text('Reset Password')),TextButton(onPressed:busy?null:changeEmail,child:const Text('Request a new code'))],
    if(busy)const LinearProgressIndicator(),if(status!=null&&status!=_incorrectEmail)Padding(padding:const EdgeInsets.all(10),child:Text(status!)),TextButton(onPressed:busy?null:()async{if(done&&widget.fromAccount)await FirebaseAuth.instance.signOut();if(context.mounted)Navigator.pop(context);},child:Text(done?'Back to Login':widget.fromAccount?'Back to Account':'Back to Login')),
  ]))));
}

Future<void> saveWelcomeArea(SharedPreferences prefs,String uid,Area selected) async {
  final key='lucalby_${uid}_';
      if(needsWelcome(false,selected.city,selected.name))throw StateError('Invalid area');
      if(!await prefs.setBool('${key}welcome_pending',true))throw StateError('Save failed');
      final pin = selected.point;
      if (pin != null) {
        if (!await prefs.setDouble('${key}latitude', pin.latitude) ||
            !await prefs.setDouble('${key}longitude', pin.longitude)) {
          throw StateError('Point save failed');
        }
      } else {
        await prefs.remove('${key}latitude');
        await prefs.remove('${key}longitude');
      }
      if (!await prefs.setString('${key}city', selected.city) ||
          !await prefs.setString('${key}area', selected.name) ||
          !await prefs.setBool('${key}welcome_pending',false)) {
        throw StateError('Area save failed');
      }
}

// The feed owns the existing header and navigation. Only this card scrolls.
class LocalbyWelcomeScreen extends StatelessWidget {
  const LocalbyWelcomeScreen({super.key, required this.onUpdate, required this.onManual});
  final VoidCallback? onUpdate;
  final VoidCallback? onManual;

  @override
  Widget build(BuildContext context) {
    return Material(color: canvas, child: LayoutBuilder(builder: (context, box) {
      final width = math.min(460.0, box.maxWidth - 28);
      final compact = box.maxHeight < 550;
      final gap = compact ? 8.0 : 14.0;
      final height = math.min(width * 9 / 16,
          math.max(122.0, box.maxHeight - (compact ? 270 : 308)));
      const copy = TextStyle(fontSize: 15, height: 1.32, color: Color(0xff505a6b));
      return SingleChildScrollView(
        primary: false,
        padding: EdgeInsets.symmetric(vertical: gap, horizontal: 14),
        child: Center(child: SizedBox(width: width, child: Material(
          color: Colors.white, elevation: 3, shadowColor: const Color(0x44092440),
          borderRadius: BorderRadius.circular(21), clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipPath(clipper: const _WelcomeCurve(0), child: ColoredBox(
              color: gold, child: ClipPath(clipper: const _WelcomeCurve(2.5),
                child: Image.asset('assets/localby_welcome_final.webp',
                  width: width, height: height, fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.12)),
              ),
            )),
            Padding(padding: EdgeInsets.fromLTRB(16, gap + 3, 16, 6),
              child: Column(children: [
                Text('Welcome to Localby!', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: width < 330 ? 23 : 27,
                    fontWeight: FontWeight.w900, letterSpacing: -0.6, color: brand)),
                const SizedBox(height: 6),
                const Text('Get help, find services, make plans or learn something new.',
                  textAlign: TextAlign.center, style: copy),
                SizedBox(height: gap),
                Container(width: 50, height: 2, color: gold),
                SizedBox(height: gap),
                const Text('Choose your area to see nearby posts and share your own.',
                  textAlign: TextAlign.center, style: copy),
                SizedBox(height: gap + 4),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  onPressed: onUpdate,
                  style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white,
                    minimumSize: const Size(0, 49), padding: const EdgeInsets.all(10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  icon: const Icon(Icons.my_location, color: gold),
                  label: const Text('Update Location', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                )),
                TextButton.icon(onPressed: onManual,
                  style: TextButton.styleFrom(foregroundColor: brand, minimumSize: const Size(0, 48)),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Choose area manually', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
              ])),
          ]),
        ))),
      );
    }));
  }
}

class _WelcomeCurve extends CustomClipper<Path> {
  const _WelcomeCurve(this.inset);
  final double inset;
  @override
  Path getClip(Size size) {
    final bottom = size.height - inset;
    final bend = size.height * .10;
    return Path()..lineTo(size.width, 0)..lineTo(size.width, bottom - bend)
      ..quadraticBezierTo(size.width / 2, bottom + bend, 0, bottom - bend)..close();
  }
  @override
  bool shouldReclip(_WelcomeCurve oldClipper) => oldClipper.inset != inset;
}
