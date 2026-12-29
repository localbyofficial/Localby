part of 'main.dart';

const _ink = Color(0xFF101E35);
const _muted = Color(0xFF536274);
const _line = Color(0xFFDCE4EE);

class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.name, required this.icon, required this.description, required this.selected, required this.onTap});
  final String name, description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override Widget build(BuildContext context) => Material(
    color: Colors.transparent, borderRadius: BorderRadius.circular(15),
    child: InkWell(onTap: onTap,borderRadius: BorderRadius.circular(15),child: Ink(
      height: 86, decoration: BoxDecoration(color: selected ? null : Colors.white,
        gradient: selected ? const LinearGradient(colors:[Color(0xFF305779),Color(0xFF082747)],begin:Alignment.topLeft,end:Alignment.bottomRight) : null,
        borderRadius: BorderRadius.circular(15),border: Border.all(color: selected ? Colors.transparent : _line),
        boxShadow: [BoxShadow(color: brand.withAlpha(selected ? 40 : 9),blurRadius: 8,offset: const Offset(0,3))]),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3,vertical: 7),child: Column(mainAxisAlignment: MainAxisAlignment.center,children:[
        Icon(icon,size: 25,color: selected ? Colors.white : brand),const SizedBox(height:5),
        FittedBox(fit:BoxFit.scaleDown,child:Text(name,style:TextStyle(color:selected?Colors.white:_ink,fontSize:13,fontWeight:FontWeight.w800))),
        const SizedBox(height: 3),FittedBox(fit:BoxFit.scaleDown,child:Text(description,style:TextStyle(color:selected?Colors.white:_muted,fontSize:10))),
      ])),
    )),
  );
}

String _description(String category) => category == learnTeach ? 'Find someone to learn from or offer lessons online or nearby.' : category == 'Services' ? 'Find or recommend useful local services and contacts.' : category == letsGo ? 'Find someone nearby to join your everyday plans.' : 'Ask neighbors for advice, information or quick help.';

class PostTypePage extends StatelessWidget {
  const PostTypePage({super.key});
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title:const Text('Create post')),body: SafeArea(child: ListView(padding:const EdgeInsets.all(18),children:[
    const Text('Choose where your post fits best.',style:TextStyle(fontSize:23,fontWeight:FontWeight.w800,color:_ink,height:1.2)),
    const SizedBox(height:8),const Text('Share a question, requirement or plan with your community.',style:TextStyle(color:_muted,fontSize:14,height:1.4)),const SizedBox(height:24),
    for(final category in postTypes) Padding(padding:const EdgeInsets.only(bottom:14),child: Material(color:Colors.white,borderRadius:BorderRadius.circular(20),child:InkWell(borderRadius:BorderRadius.circular(20),onTap:()=>Navigator.pop(context,category),child:Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(border:Border.all(color:_line),borderRadius:BorderRadius.circular(20),boxShadow:const [BoxShadow(color:Color(0x09082747),blurRadius:12,offset:Offset(0,5))]),child:Row(children:[
      Container(width:64,height:72,decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFFFFF3DB),Color(0xFFE2ECF7)]),borderRadius:BorderRadius.circular(17)),child:Icon(categoryIcon(category),color:brand,size:35)),const SizedBox(width:15),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(category,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800,color:_ink)),const SizedBox(height:5),Text(_description(category),style:const TextStyle(fontSize:13,height:1.35,color:_muted))])),const SizedBox(width:5),const Icon(Icons.chevron_right,color:brand),
    ]))))),
    const SizedBox(height:12),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFFEEF3F8),borderRadius:BorderRadius.circular(18)),child:const Row(children:[Icon(Icons.auto_awesome,color:brand,size:30),SizedBox(width:13),Expanded(child:Text('Four simple ways to connect with your neighborhood.',style:TextStyle(color:_ink,fontSize:14,fontWeight:FontWeight.w600,height:1.4)))])),
  ])));
}

bool guidedCategory(String category) => category == letsGo || category == learnTeach || category == 'Services';
List<(String,IconData)> categoryChoices(String category) => category == learnTeach ? const [
 ('Software',Icons.computer),('Instruments',Icons.music_note),('Subjects',Icons.menu_book),('Languages',Icons.translate),('Editing',Icons.movie_outlined),('Other',Icons.more_horiz)
] : category == 'Services' ? const [
 ('Housing & Rent',Icons.home_outlined),('Maid & Cook',Icons.restaurant_outlined),('Mechanic',Icons.car_repair),('Electrician',Icons.bolt),('Plumber',Icons.plumbing),('Other',Icons.more_horiz)
] : category == letsGo ? const [
 ('Sports',Icons.sports_tennis),('Gym',Icons.fitness_center),('Bike Ride',Icons.directions_bike),('Walk',Icons.directions_walk),('Travel',Icons.luggage),('Other',Icons.more_horiz)
] : const [('Local advice',Icons.forum_outlined),('Quick help',Icons.volunteer_activism_outlined),('Recommendations',Icons.star_outline)];
class CategoryGuide extends StatefulWidget {
 const CategoryGuide({super.key,required this.category,this.onPost,this.initialChoice='',this.initialCustom='',this.onSelection});
 final String category,initialChoice,initialCustom;
 final void Function(String,String)? onPost,onSelection;
 @override State<CategoryGuide> createState()=>_CategoryGuideState();
}
class _CategoryGuideState extends State<CategoryGuide> {
 bool expanded = false;
 late String selected=widget.initialChoice;
 late final custom=TextEditingController(text:widget.initialCustom);
 @override void dispose(){custom.dispose();super.dispose();}
 bool get ready=>categoryChoices(widget.category).any((item)=>item.$1==selected)&&(selected!='Other'||custom.text.trim().isNotEmpty&&custom.text.trim().length<=30&&!containsAbuse(custom.text.trim()));
 void notify(){widget.onSelection?.call(selected,custom.text.trim());}
 @override Widget build(BuildContext context){
 final category=widget.category;final service=category=='Services';final activity=category==letsGo;
 final heading=category==learnTeach?'Learn something.\nTeach someone.':service?'Local needs.\nLocal solutions.':activity?'Plans hain,\npartner nahi?':'Need a little\nlocal help?';
 final guided=guidedCategory(category);
 final selectionColor=activity?const Color(0xFF087B80):service?amberInk:const Color(0xFF153A65);
 final canPost=!guided||ready;
 final collapsible=guided&&widget.onPost!=null;
 final localHelp=category=='Local Help';
 final localHelpFeed=localHelp&&widget.onPost!=null;
 final compact=guided||localHelp;
 // Equal compact tiles for all three guided categories. Allow room for accessibility text scaling.
 final tileHeight=guided?60.0+2*(MediaQuery.textScalerOf(context).scale(11)-11).clamp(0.0, double.infinity):83.0;
 return Container(padding:EdgeInsets.all(compact?10:12),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(21),border:Border.all(color:_line)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Container(padding:compact?const EdgeInsets.fromLTRB(12,8,8,8):const EdgeInsets.fromLTRB(14,13,8,13),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFFFFF3DB),Color(0xFFE2ECF7)],begin:Alignment.topLeft,end:Alignment.bottomRight),borderRadius:BorderRadius.circular(16)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(heading,style:const TextStyle(fontSize:21,height:1.08,fontWeight:FontWeight.w900,color:Color(0xFF082747))),SizedBox(height:compact?5:8),Text(_description(category),style:const TextStyle(fontSize:12,height:1.35,color:_muted))])),SizedBox(width:compact?82:100,height:compact?78:106,child:CustomPaint(painter:_GuideArt(service:service,activity:activity)))])),
      if (!localHelp || localHelpFeed) SizedBox(height:compact?9:12),
      if(collapsible || localHelpFeed) SizedBox(width:double.infinity,child:FilledButton(
        style:FilledButton.styleFrom(backgroundColor:brand,foregroundColor:Colors.white),
        onPressed: () {
          if (localHelpFeed) {
            widget.onPost!('', '');
          } else {
            setState(()=>expanded=!expanded);
          }
        },
        child:Row(children:[const Icon(Icons.add,color:gold),const SizedBox(width:8),
          const Expanded(child:Text('Create your post',textAlign:TextAlign.center)),
          Icon(expanded?Icons.keyboard_arrow_up:Icons.keyboard_arrow_down),
        ]),
      )),
      if(!localHelp&&(!collapsible||expanded)) ...[
      if(collapsible) const SizedBox(height:10),
      if(guided) Row(children:[Expanded(child:Text(activity?'Choose your activity *':service?'Choose a service *':'Choose your learning category *',style:const TextStyle(fontWeight:FontWeight.w800,color:brand))),const Text('Select one',style:TextStyle(fontSize:12,color:_muted))]),
      SizedBox(height:guided?6:8),
      LayoutBuilder(builder:(context,box){
        final width=(box.maxWidth-12)/3;
        return Wrap(spacing:6,runSpacing:6,children:[
          for(final item in categoryChoices(category))
            SizedBox(width:width,height:tileHeight.toDouble(),child:Semantics(
              selected:guided?selected==item.$1:null,button:guided,
              child:Material(color:Colors.transparent,borderRadius:BorderRadius.circular(12),child:InkWell(
                borderRadius:BorderRadius.circular(12),
                onTap:!guided?null:(){setState(()=>selected=item.$1);notify();},
                child:Ink(padding:EdgeInsets.all(guided?3:5),decoration:BoxDecoration(
                  color:guided&&selected==item.$1?selectionColor:const Color(0xFFF7F9FC),
                  border:Border.all(color:guided&&selected==item.$1?selectionColor:_line),
                  borderRadius:BorderRadius.circular(12)),
                  child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                    Icon(item.$2,color:guided&&selected==item.$1?Colors.white:brand,size:guided?20:23),
                    SizedBox(height:guided?3:4),
                    Text(item.$1,maxLines:2,textAlign:TextAlign.center,style:TextStyle(fontSize:11,fontWeight:FontWeight.w700,color:guided&&selected==item.$1?Colors.white:_ink)),
                  ]),
                ),
              )),
            )),
        ]);
      }),
      if(guided&&selected=='Other') Padding(padding:const EdgeInsets.only(top:10),child:TextField(controller:custom,maxLength:30,onChanged:(_){setState((){});notify();},decoration:InputDecoration(labelText:activity?'Enter your activity *':service?'Enter your service *':'Enter your skill *'))),
      if(guided&&!ready) Padding(padding:const EdgeInsets.only(top:7),child:Text(selected=='Other'?'Enter a valid name to continue.':'Select one option to continue.',style:const TextStyle(fontSize:12,color:_muted))),
      if(widget.onPost!=null) Padding(padding:EdgeInsets.only(top:guided?8:12),child:SizedBox(width:double.infinity,child:FilledButton.icon(
        style:FilledButton.styleFrom(backgroundColor:amberInk,foregroundColor:Colors.white,disabledBackgroundColor:const Color(0xFFF1DFC7),disabledForegroundColor:const Color(0xFF806849)),
        onPressed:canPost?(){
          final choice=selected;
          final value=custom.text.trim();
          if(collapsible){setState((){expanded=false;selected='';custom.clear();});}
          widget.onPost!(choice,value);
        }:null,
        icon:Icon(collapsible?Icons.arrow_forward:Icons.add),label:Text(collapsible?'Continue':activity?(ready?'Post your ${selected=='Other'?custom.text.trim():selected} plan':'Post your plan'):service?'Post your requirement':'Create your post'),
      ))),
      ],
 ]));}
}

Future<bool> categorySafetyCheck(BuildContext context,String category,{bool interest=false}) async {
 final activity=isActivity(category); final learn=category==learnTeach;
 final lines=activity?const ['Always meet in safe, public places.','Avoid late-night plans with strangers.','Never send money to strangers.','Do not share sensitive personal information.','Report suspicious or inappropriate behaviour.','Never drive or ride with an intoxicated person.','Respect personal boundaries and consent.']:learn?const ['Discuss and agree on fees before starting classes.',"Verify the tutor’s or learner’s credentials.",'Avoid advance payments to unverified users.','Prefer online classes or meet in safe, public places.','Report fraud or inappropriate behaviour.']:const ['Discuss and agree on service charges before work begins.','Verify the service provider’s identity and experience.','Avoid advance payments to unverified users.','Do not share sensitive personal information.','Report fraud or inappropriate behaviour.'];
 var agreed = false;
 final heading = activity ? 'Your safety comes first' : learn
     ? 'Learn safely, teach responsibly' : 'Use services safely';
 final disclaimer = activity
     ? 'Localby only connects users and does not organize or supervise activities.'
     : learn
         ? 'Localby only connects learners and tutors. Localby does not verify qualifications, handle payments or guarantee teaching quality.'
         : 'Localby only connects users and does not verify providers, handle payments or guarantee service quality.';
 final agreement = activity
     ? 'I am 18+ and agree to the safety guidelines and Terms & Conditions.'
     : 'I agree to the safety guidelines and Terms & Conditions.';
 const navy = Color(0xFF082747);
 const gold = Color(0xFFFFC65C);
 return await showDialog<bool>(
   context: context,
   barrierDismissible: false,
   builder: (dialogContext) => StatefulBuilder(
     builder: (ctx, setDialog) => Dialog(
       backgroundColor: Colors.white,
       surfaceTintColor: Colors.transparent,
       insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
       clipBehavior: Clip.antiAlias,
       child: ConstrainedBox(
         constraints: const BoxConstraints(maxWidth: 420),
         child: SingleChildScrollView(
           child: Column(
             mainAxisSize: MainAxisSize.min,
             crossAxisAlignment: CrossAxisAlignment.stretch,
             children: [
               Container(
                 padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                 decoration: const BoxDecoration(
                   gradient: LinearGradient(
                     colors: [Color(0xFF173E61), navy],
                     begin: Alignment.topLeft,
                     end: Alignment.bottomRight,
                   ),
                   border: Border(bottom: BorderSide(color: gold, width: 3)),
                 ),
                 child: Column(children: [
                   Container(
                     width: 48, height: 48,
                     decoration: BoxDecoration(
                       color: const Color(0xFF294762),
                       shape: BoxShape.circle,
                       border: Border.all(color: gold),
                     ),
                     child: const Icon(Icons.verified_user_outlined,
                         color: gold, size: 27),
                   ),
                   const SizedBox(height: 10),
                   Text(heading, textAlign: TextAlign.center,
                     style: const TextStyle(color: Colors.white, fontSize: 21,
                       height: 1.2, fontWeight: FontWeight.w800)),
                   const SizedBox(height: 5),
                   const Text('Please review these safety guidelines.',
                     textAlign: TextAlign.center,
                     style: TextStyle(color: Color(0xFFE0EAF3), fontSize: 13,
                       height: 1.35)),
                 ]),
               ),
               Padding(
                 padding: const EdgeInsets.fromLTRB(17, 15, 17, 17),
                 child: Column(
                   crossAxisAlignment: CrossAxisAlignment.stretch,
                   children: [
                     const Text('SAFETY GUIDELINES', style: TextStyle(
                       color: navy, fontSize: 11, letterSpacing: 1.1,
                       fontWeight: FontWeight.w800)),
                     const SizedBox(height: 10),
                     for (final line in lines) Padding(
                       padding: const EdgeInsets.only(bottom: 12),
                       child: Row(
                         crossAxisAlignment: CrossAxisAlignment.start,
                         children: [
                           Container(width: 25, height: 25,
                             decoration: const BoxDecoration(
                               color: Color(0xFFFFF2D9), shape: BoxShape.circle),
                             child: const Icon(Icons.check_rounded,
                               color: Color(0xFF945200), size: 17)),
                           const SizedBox(width: 10),
                           Expanded(child: Padding(
                             padding: const EdgeInsets.only(top: 2),
                             child: Text(line, style: const TextStyle(
                               color: navy, fontSize: 14, height: 1.4,
                               fontWeight: FontWeight.w600)))),
                         ],
                       ),
                     ),
                     Container(
                       padding: const EdgeInsets.all(12),
                       decoration: BoxDecoration(
                         color: const Color(0xFFF0F5FA),
                         border: Border.all(color: const Color(0xFFD6E2EE)),
                         borderRadius: BorderRadius.circular(12)),
                       child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                         children: [
                           const Icon(Icons.info_outline, color: navy, size: 19),
                           const SizedBox(width: 9),
                           Expanded(child: Column(
                             crossAxisAlignment: CrossAxisAlignment.start,
                             children: [
                               const Text('Important', style: TextStyle(
                                 color: navy, fontSize: 13, fontWeight: FontWeight.w800)),
                               const SizedBox(height: 4),
                               Text(disclaimer, style: const TextStyle(
                                 color: navy, fontSize: 12.5, height: 1.45)),
                             ],
                           )),
                         ]),
                     ),
                     const SizedBox(height: 12),
                     Material(
                       color: agreed ? const Color(0xFFEDF5F2) : const Color(0xFFF8F9FB),
                       shape: RoundedRectangleBorder(
                         borderRadius: BorderRadius.circular(12),
                         side: BorderSide(color: agreed ? const Color(0xFF44816A) : _line)),
                       clipBehavior: Clip.antiAlias,
                       child: CheckboxListTile(
                         contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                         value: agreed,
                         activeColor: navy,
                         checkColor: Colors.white,
                         onChanged: (v) => setDialog(() => agreed = v == true),
                         title: Text(agreement, style: const TextStyle(
                           color: navy, fontSize: 13.5, height: 1.4,
                           fontWeight: FontWeight.w600)),
                         controlAffinity: ListTileControlAffinity.leading,
                       ),
                     ),
                     const SizedBox(height: 14),
                     FilledButton.icon(
                       style: FilledButton.styleFrom(
                         backgroundColor: navy, foregroundColor: gold,
                         disabledBackgroundColor: const Color(0xFFE4EAF0),
                         disabledForegroundColor: const Color(0xFF586879),
                         minimumSize: const Size(0, 50),
                         padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                       ),
                       onPressed: agreed ? () => Navigator.pop(dialogContext, true) : null,
                       icon: const Icon(Icons.shield_outlined, size: 20),
                       label: Text(interest ? 'Agree & Send Interest' : 'Agree & Post',
                         textAlign: TextAlign.center,
                         style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                     ),
                     const SizedBox(height: 4),
                     TextButton(
                       style: TextButton.styleFrom(foregroundColor: navy),
                       onPressed: () => Navigator.pop(dialogContext, false),
                       child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
                     ),
                   ],
                 ),
               ),
             ],
           ),
         ),
       ),
     ),
   ),
 ) ?? false;
}

// Small original vector artwork, no network assets or extra dependencies.
class _GuideArt extends CustomPainter {
  const _GuideArt({required this.service,required this.activity});
  final bool service,activity;
  @override void paint(Canvas canvas,Size size){
    canvas.save();canvas.scale(size.width/100,size.height/106);
    final p=Paint()..isAntiAlias=true;
    void circle(double x,double y,double r,Color c){canvas.drawCircle(Offset(x,y),r,p..color=c);}
    void rect(double x,double y,double w,double h,double r,Color c){canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x,y,w,h),Radius.circular(r)),p..color=c);}
    void line(double x,double y,double a,double b,Color c,double w){canvas.drawLine(Offset(x,y),Offset(a,b),p..color=c..strokeWidth=w..strokeCap=StrokeCap.round);}
    const purple=Color(0xFF234D70),dark=Color(0xFF132D49),skin=Color(0xFFF1B78C),mint=Color(0xFF54BBA9);
    circle(50,53,47,const Color(0xFFD9E8F5));circle(83,18,4,Colors.white);circle(13,29,3,Colors.white);rect(8,91,84,5,3,const Color(0xFFBCD2E5));
    if(service){
      final roof=Path()..moveTo(9,45)..lineTo(43,18)..lineTo(77,45)..close();canvas.drawPath(roof,p..color=purple);rect(17,43,52,42,5,Colors.white);rect(37,59,15,26,3,const Color(0xFFB3CBE0));rect(23,49,10,12,2,mint);rect(54,49,10,12,2,mint);
      rect(63,63,29,23,5,dark);rect(71,58,13,7,3,dark);line(67,72,88,72,const Color(0xFFF6B956),3);circle(78,74,3,const Color(0xFFF6B956));
    }else{
      void person(double x,double y,Color shirt){circle(x,y,12,dark);circle(x,y+3,9,skin);rect(x-15,y+15,30,39,12,shirt);line(x-11,y+22,x-17,y+39,skin,6);line(x+11,y+22,x+18,y+36,skin,6);}
      person(26,33,purple);person(70,31,mint);person(49,44,const Color(0xFFF6A36C));
      if(activity){circle(80,82,9,Colors.white);circle(80,82,3,purple);line(74,76,77,79,purple,2);line(85,86,87,89,purple,2);}else{rect(69,9,25,17,6,Colors.white);line(75,15,88,15,purple,2);line(75,20,84,20,purple,2);}
    }
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _GuideArt oldDelegate)=>oldDelegate.service!=service||oldDelegate.activity!=activity;
}
