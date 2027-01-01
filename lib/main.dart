import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'device.dart';
import 'store.dart';
import 'model.dart';
import 'screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pl_PL');
  try{
    final model=Model(await Store.open(),Security());
    await model.init();
    runApp(Assistant(model:model));
  }catch(_){
    runApp(const MaterialApp(home:Scaffold(body:Center(child:Padding(padding:EdgeInsets.all(24),child:Text('Nie udało się otworzyć bazy lub zabezpieczeń Personal Assistant. Nie usuwaj danych aplikacji; sprawdź konfigurację telefonu.'))))));
  }
}
class Assistant extends StatefulWidget{
  final Model model;const Assistant({super.key,required this.model});
  @override State<Assistant> createState()=>_AssistantState();
}
class _AssistantState extends State<Assistant> with WidgetsBindingObserver{
  final navKey=GlobalKey<NavigatorState>();
  String? pendingReminder;
  bool routing=false;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.model.addListener(routeReminder);
    channel.setMethodCallHandler((call) async {if(call.method=='notificationOpened')await readReminder();});
    WidgetsBinding.instance.addPostFrameCallback((_)=>readReminder());
  }
  Future<void> readReminder() async{
    final id=await consumeReminder();
    if(!mounted)return;
    if(id!=null)pendingReminder=id;
    routeReminder();
  }
  void routeReminder(){
    if(!mounted||widget.model.locked||pendingReminder==null||routing)return;
    routing=true;
    WidgetsBinding.instance.addPostFrameCallback((_){
      routing=false;
      if(!mounted||widget.model.locked||pendingReminder==null)return;
      final nav=navKey.currentState;
      if(nav==null)return;
      final id=pendingReminder!;pendingReminder=null;
      final entries=widget.model.visible.where((e)=>e.id==id).toList();
      // An obsolete notification opens the reminder list, never a hidden item.
      nav.push(MaterialPageRoute(builder:(_)=>entries.isEmpty?DuePage(model:widget.model):EntryPage(model:widget.model,id:id)));
    });
  }
  @override void dispose(){
    channel.setMethodCallHandler(null);
    widget.model.removeListener(routeReminder);
    WidgetsBinding.instance.removeObserver(this);widget.model.dispose();super.dispose();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.paused||state==AppLifecycleState.hidden){widget.model.background();}
    if(state==AppLifecycleState.resumed){widget.model.resume();readReminder();}
  }
  ThemeData theme(Brightness brightness){
    final dark=brightness==Brightness.dark;
    final base=ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:Color(widget.model.accent),brightness:brightness),brightness:brightness,useMaterial3:true);
    return base.copyWith(scaffoldBackgroundColor:dark?const Color(0xff101724):const Color(0xfff2f5fc),
      appBarTheme:AppBarTheme(backgroundColor:dark?const Color(0xff101724):const Color(0xfff2f5fc),surfaceTintColor:Colors.transparent,titleTextStyle:TextStyle(color:base.colorScheme.onSurface,fontWeight:FontWeight.w800,fontSize:21)),
      cardTheme:const CardThemeData(elevation:0,margin:EdgeInsets.only(bottom:8),shape:RoundedRectangleBorder(borderRadius:BorderRadius.all(Radius.circular(17)))),
      navigationBarTheme:NavigationBarThemeData(backgroundColor:dark?const Color(0xff172032):Colors.white,height:70,labelTextStyle:WidgetStateProperty.all(const TextStyle(fontSize:11,fontWeight:FontWeight.w600))),
      inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:dark?const Color(0xff1a2537):Colors.white,border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)),
      filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)))));
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:widget.model,builder:(c,_)=>MaterialApp(
    debugShowCheckedModeBanner:false,navigatorKey:navKey,title:'Personal Assistant',locale:const Locale('pl','PL'),
    supportedLocales:const [Locale('pl','PL'),Locale('en','US')],localizationsDelegates:GlobalMaterialLocalizations.delegates,
    theme:theme(Brightness.light),darkTheme:theme(Brightness.dark),themeMode:widget.model.theme,
    home:Home(model:widget.model),
    builder:(c,child)=>Stack(fit:StackFit.expand,children:[
      ExcludeSemantics(excluding:widget.model.locked,child:IgnorePointer(ignoring:widget.model.locked,child:child??const SizedBox())),
      if(widget.model.locked)LockScreen(model:widget.model)
    ])));
}
class LockScreen extends StatefulWidget{
  final Model model;const LockScreen({super.key,required this.model});@override State<LockScreen> createState()=>_LockScreenState();
}
class _LockScreenState extends State<LockScreen>{
  final pin=TextEditingController();String? error;bool busy=false;
  @override void dispose(){pin.dispose();super.dispose();}
  Future<void> verify({bool bio=false}) async{
    if(busy)return;setState(()=>busy=true);
    try{
      final ok=bio?await widget.model.security.unlockBio():await widget.model.security.verify(pin.text);
      if(ok){pin.clear();await widget.model.setLocked(false);}
      else if(mounted)setState(()=>error=bio?'Biometria nie potwierdziła dostępu. Użyj PIN-u.':'Nieprawidłowy PIN.');
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext c)=>Material(color:Theme.of(c).scaffoldBackgroundColor,child:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(28),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:380),child:Column(mainAxisSize:MainAxisSize.min,children:[
    Container(padding:const EdgeInsets.all(24),decoration:BoxDecoration(color:Theme.of(c).colorScheme.primary,borderRadius:BorderRadius.circular(28)),child:const Icon(Icons.calendar_today_rounded,color:Colors.white,size:50)),const SizedBox(height:24),Text('Personal Assistant',style:Theme.of(c).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),const SizedBox(height:8),const Text('Odblokuj aplikację'),const SizedBox(height:28),
    if(widget.model.security.mode=='bio')...[
      FilledButton.icon(onPressed:busy?null:()=>verify(bio:true),icon:const Icon(Icons.fingerprint),label:const Text('Użyj biometrii')),const SizedBox(height:18),
      const Text('Lub wpisz zapasowy PIN'),const SizedBox(height:10),
    ],
    TextField(controller:pin,obscureText:true,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'PIN',prefixIcon:Icon(Icons.lock_outline)),onSubmitted:(_)=>verify()),
    const SizedBox(height:10),if(error!=null)Text(error!,style:TextStyle(color:Theme.of(c).colorScheme.error)),const SizedBox(height:10),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:()=>verify(),child:Text(busy?'Sprawdzanie…':'Odblokuj kodem PIN')))
  ]))))));
}
