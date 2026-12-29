import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as maps;

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  test('upgrade, first login, pending, complete and invalid locations',(){
    expect(needsWelcome(null,null,null),isTrue);
    expect(needsWelcome(false,'Gurugram','  '),isTrue);
    expect(needsWelcome(false,'Gurugram','Location not set'),isTrue);
    expect(needsWelcome(true,'Gurugram','U Block'),isTrue);
    expect(needsWelcome(null,'Gurugram','U Block'),isFalse);
    expect(needsWelcome(false,'Gurugram','U Block'),isFalse);
  });
  test('map and manual save are account-scoped without a pending key',()async{
    SharedPreferences.setMockInitialValues({});
    final prefs=await SharedPreferences.getInstance();
    await saveWelcomeArea(prefs,'one',const Area('Gurugram','U Block',point:maps.LatLng(28.49,77.1)));
    expect(prefs.getDouble('lucalby_one_latitude'),28.49);
    expect(prefs.getBool('lucalby_one_welcome_pending'),false);
    expect(prefs.containsKey('lucalby_two_city'),isFalse);
    await saveWelcomeArea(prefs,'one',const Area('Gurugram','B Block'));
    expect(prefs.containsKey('lucalby_one_latitude'),isFalse);
    expect(prefs.getString('lucalby_one_area'),'B Block');
    await expectLater(saveWelcomeArea(prefs,'one',const Area('','')),throwsStateError);
    expect(prefs.getString('lucalby_one_area'),'B Block');
  });
  testWidgets('cancel manual selection stays on welcome',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Builder(builder:(context)=>LocalbyWelcomeScreen(
      onManual:()=>showDialog<Area>(context:context,builder:(_)=>const AreaDialog()),onUpdate:(){}))));
    await tester.ensureVisible(find.text('Choose area manually'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose area manually'));await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));await tester.pumpAndSettle();
    expect(find.text('Welcome to Localby!'),findsOneWidget);
  });
  testWidgets('legacy role, keyword, subject tag and label',(tester)async{
    for(final teach in [true,false]){
      final d={'category':learnTeach,'text':teach?'I want to Teach: Revit':'I want to Learn: Revit','topic':'Software'};
      expect(lessonRole(d),teach?'Tutors':'Learners');
      expect(matchesPostKeyword(d,'rev software'),isTrue);
      expect(matchesPostKeyword(d,'music'),isFalse);
      expect(postBody(d),'Revit');
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:postTags(d))));
      expect(find.text(teach?'Offering Lessons':'Looking for a Tutor'),findsOneWidget);
      expect(find.text('Software'),findsOneWidget);
    }
    expect(lessonRole({'text':'I want to Learn: X','category':'Services'}),'');
  });
  test('privacy fields and plan counts',(){
    expect(safePublicBio('Email me at test@example.com'),isFalse);
    expect(safePublicBio('Call 1234567890'),isFalse);
    expect(safePublicBio('Flat 42'),isFalse);
    expect(safePublicBio('I teach music.'),isTrue);
    final r={'status':'accepted','ownerUnread':2,'memberUnread':1};
    expect(planUnread(r,true),2);expect(planUnread(r,false),1);
    expect(planUnread({...r,'status':'pending'},true),0);
    expect(planUnread(null,false),0);
  });
  test('pull single-flight and failure recovery',()async{
    final lock=PullLock(),done=Completer<void>();
    var calls=0;
    Future<void> fetch(){calls++;return done.future;}
    final a=lock.run(fetch),b=lock.run(fetch);
    expect(calls,1);done.complete();await Future.wait([a,b]);
    await expectLater(lock.run(()async{throw StateError('offline');}),throwsStateError);
    await lock.run(fetch);expect(calls,2);
  });
  test('default and legacy invites point directly to the Localby APK', () {
    const page = 'https://github.com/piousahuja-rgb/Localby/releases/latest';
    const apk = '$page/download/Localby.apk';
    expect(landingLink(const InvitePage().landingUrl), apk);
    expect(landingLink(page), apk);
    expect(landingLink(apk), apk);
    expect(landingLink('$page/download/Other.apk'), isNull);
    expect(landingLink('$apk?redirect=1'), isNull);
  });

  testWidgets('configured invite page displays its QR code', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: InvitePage(
      landingUrl: 'https://github.com/piousahuja-rgb/Localby/releases/latest')));
    expect(find.text('Scan to download Localby'), findsOneWidget);
    expect(find.textContaining('Invites will be available'), findsNothing);
  });
  testWidgets('invites stay disabled until configured',(tester)async{
    expect(landingLink(''),isNull);expect(landingLink('http://test.invalid'),isNull);
    expect(landingLink('https://example.com/file.apk'),isNull);
    await tester.pumpWidget(const MaterialApp(home:InvitePage(landingUrl: '')));
    expect(find.textContaining('Invites will be available'),findsOneWidget);
  });
}
