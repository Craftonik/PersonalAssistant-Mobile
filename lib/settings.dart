import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'protocol.dart';
import 'model.dart';
import 'device.dart';
import 'screens.dart';
import 'update_screen.dart';
import 'devices_screen.dart';
import 'runtime_policy.dart';
import 'diagnostics_screen.dart';
import 'widget_settings.dart';

Future<String?> askSecret(BuildContext c,String title,String label,{String hint='',bool numeric=false,bool twice=false}) async{
  final a=TextEditingController(),b=TextEditingController();
  String? error;
  final result=await showDialog<String>(context:c,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:Text(title),content:Column(mainAxisSize:MainAxisSize.min,children:[
    if(hint.isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:10),child:Text(hint)),
    TextField(controller:a,obscureText:true,keyboardType:numeric?TextInputType.number:TextInputType.text,decoration:InputDecoration(labelText:label),autofillHints:const []),
    if(twice)...[const SizedBox(height:8),TextField(controller:b,obscureText:true,keyboardType:numeric?TextInputType.number:TextInputType.text,decoration:const InputDecoration(labelText:'Powtórz'),autofillHints:const [])],
    if(error!=null)Text(error!,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
  ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Anuluj')),FilledButton(onPressed:(){if(a.text.isEmpty||twice&&a.text!=b.text){set(()=>error='Wpisy muszą być identyczne i niepuste.');return;}Navigator.pop(ctx,a.text);},child:const Text('OK'))])));
  a.dispose();b.dispose();return result;
}
class SettingsList extends StatelessWidget{
  final Model model;const SettingsList({super.key,required this.model});
  @override Widget build(BuildContext c){
    final m=model;
    void open(Widget w)=>Navigator.push(c,MaterialPageRoute(builder:(_)=>w));
    Widget tile(IconData i,String title,String subtitle,Widget w)=>Card(child:ListTile(leading:Icon(i,color:Theme.of(c).colorScheme.primary),title:Text(title),subtitle:Text(subtitle),trailing:const Icon(Icons.chevron_right),onTap:()=>open(w)));
    return ListView(padding:const EdgeInsets.all(16),children:[
      tile(Icons.palette_outlined,'Wygląd','Motyw i kolor akcentu',AppearancePage(model:m)),
      tile(Icons.grid_view,'Moduły na urządzeniu','Niezależna widoczność na każdym telefonie',ModulesSettings(model:m)),
      tile(Icons.lock_outline,'Zabezpieczenia','Brak / PIN / biometria z PIN-em',SecurityPage(model:m)),
      tile(Icons.cloud_sync_outlined,'Synchronizacja',m.sync.state,SyncPage(model:m)),
      tile(Icons.notifications_active_outlined,'Powiadomienia i prywatność','Przypomnienia, poufne dane i widżet',PrivacyPage(model:m)),
      tile(Icons.widgets_outlined,'Widżety','Wybór, podgląd i prywatność',WidgetSettingsPage(model:m)),
      tile(Icons.fact_check_outlined,'Diagnostyka','Synchronizacja, baza i uprawnienia',DiagnosticsPage(model:m)),
      tile(Icons.backup_outlined,'Kopie zapasowe','Eksport, import i kopie automatyczne',BackupPage(model:m)),
      tile(Icons.system_update_outlined,'Aktualizacje',m.updates.available?'Dostępna aktualizacja':m.updates.version,UpdatesPage(model:m)),
      tile(Icons.delete_outline,'Kosz','Przywróć lub usuń wpisy',TrashPage(model:m)),
      Padding(padding:const EdgeInsets.all(16),child:Text('Personal Assistant Mobile ${m.updates.version}\nWersja przedpremierowa · ${Platform.isIOS?'iOS':'Android'}')),
    ]);
  }
}
class AppearancePage extends StatelessWidget{
  final Model model;const AppearancePage({super.key,required this.model});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:model,builder:(c,_){
    final m=model;
    return Scaffold(appBar:AppBar(title:const Text('Wygląd')),body:ListView(padding:const EdgeInsets.all(18),children:[
      Text('Motyw',style:Theme.of(c).textTheme.titleLarge),
      for(final v in ThemeMode.values)RadioListTile<ThemeMode>(title:Text({ThemeMode.system:'Systemowy',ThemeMode.light:'Jasny',ThemeMode.dark:'Ciemny'}[v]!),value:v,groupValue:m.theme,onChanged:(v) async{if(v!=null){m.theme=v;await m.change('theme',v.index);}}),
      Text('Kolor akcentu',style:Theme.of(c).textTheme.titleLarge),const SizedBox(height:14),
      Wrap(spacing:12,runSpacing:12,children:[for(final color in [0xff2464ec,0xff0f9e84,0xff8a56e6,0xffd64b83,0xffef852e])InkWell(onTap:() async{m.accent=color;await m.change('accent',color);},borderRadius:BorderRadius.circular(26),child:CircleAvatar(radius:25,backgroundColor:Color(color),child:Icon(m.accent==color?Icons.check:null,color:Colors.white)))]),
      const SizedBox(height:24),TextFormField(initialValue:m.name,decoration:const InputDecoration(labelText:'Nazwa na pulpicie (opcjonalna)'),onChanged:(v){m.name=v;},onFieldSubmitted:(v)=>m.change('name',v)),const SizedBox(height:10),FilledButton(onPressed:() async{await m.change('name',m.name);if(c.mounted)message(c,'Zapisano nazwę.');},child:const Text('Zapisz nazwę')),
    ]));
  });
}
class ModulesSettings extends StatelessWidget{
  final Model model;const ModulesSettings({super.key,required this.model});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:model,builder:(c,_)=>Scaffold(appBar:AppBar(title:const Text('Moduły na urządzeniu')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Padding(padding:EdgeInsets.all(8),child:Text('Wyłączenie modułu ukrywa go na tym telefonie. Dane nadal są zapisane i mogą się synchronizować.')),
    for(final mod in modules)Card(child:SwitchListTile(secondary:Icon(mod.icon,color:mod.color),title:Text(mod.title),value:model.enabled.contains(mod.kind),onChanged:(v) async{if(v){model.enabled.add(mod.kind);}else{model.enabled.remove(mod.kind);}await model.change('modules',model.enabled);}))
  ])));
}
class SecurityPage extends StatefulWidget{
  final Model model;const SecurityPage({super.key,required this.model});
  @override State<SecurityPage> createState()=>_SecurityPageState();
}
class _SecurityPageState extends State<SecurityPage>{
  late String selected;late int minutes;bool busy=false;
  @override void initState(){super.initState();selected=widget.model.security.mode;minutes=widget.model.security.delay;}
  Future<void> save() async{
    if(busy)return;setState(()=>busy=true);
    final s=widget.model.security;
    try{
      if(s.mode!='none'){
        final old=await askSecret(context,'Potwierdź zmianę','Obecny PIN',numeric:true);
        if(old==null)return;if(!await s.verify(old))throw const FormatException('Nieprawidłowy PIN.');
      }
      if(!mounted)return;
      String pin='';
      if(selected!='none'){
        final v=await askSecret(context,'Ustaw zapasowy PIN','Nowy PIN',numeric:true,twice:true,hint:'4–12 cyfr. Użyjesz go zawsze, także po nieudanej biometrii.');
        if(v==null)return;pin=v;
      }
      await s.configure(selected,pin,minutes);
      await widget.model.setLocked(false);
      if(mounted)message(context,'Zabezpieczenia zapisane.');
    }catch(e){if(mounted)message(context,e is FormatException?e.message:e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Zabezpieczenia')),body:ListView(padding:const EdgeInsets.all(18),children:[
    for(final e in {'none':'Brak zabezpieczeń','pin':'Kod PIN','bio':'Odcisk palca / Face ID + zapasowy PIN'}.entries)
      Card(child:RadioListTile<String>(value:e.key,groupValue:selected,title:Text(e.value),subtitle:e.key=='bio'?const Text('Telefon wybiera dostępną metodę biometryczną. PIN jest zawsze dostępny.'):null,onChanged:busy?null:(v)=>setState(()=>selected=v!))),
    const SizedBox(height:20),const Text('Automatyczna blokada po opuszczeniu aplikacji'),
    DropdownButton<int>(value:minutes,items:[for(final n in [0,1,5,15,30])DropdownMenuItem(value:n,child:Text(n==0?'Natychmiast':'Po $n min'))],onChanged:busy?null:(v)=>setState(()=>minutes=v!)),
    const SizedBox(height:15),FilledButton(onPressed:busy?null:save,child:const Text('Zapisz zabezpieczenia')),
    if(widget.model.security.mode!='none')OutlinedButton.icon(onPressed:()=>widget.model.setLocked(true),icon:const Icon(Icons.lock),label:const Text('Zablokuj teraz')),
    const Padding(padding:EdgeInsets.symmetric(vertical:14),child:Text('Blokada chroni dostęp przez interfejs. Sama baza SQLite nie jest szyfrowana przez PIN; zabezpieczenie plików urządzenia zależy od systemu telefonu.')),
  ]));
}
class SyncPage extends StatefulWidget{
  final Model model;const SyncPage({super.key,required this.model});
  @override State<SyncPage> createState()=>_SyncPageState();
}
class _SyncPageState extends State<SyncPage>{
  Model get m=>widget.model;
  final project=TextEditingController(),key=TextEditingController(),email=TextEditingController(),password=TextEditingController(),encryption=TextEditingController();
  bool busy=false,consent=false;
  @override void dispose(){for(final c in [project,key,email,password,encryption]){c.dispose();}super.dispose();}
  Future<void> connect() async{
    setState(()=>busy=true);
    await safe(context,() async{
      await m.sync.connect(project.text,key.text,email.text,password.text,encryption.text);
      password.clear();encryption.clear();await m.sync.sync(force:true);
    });
    if(mounted)setState(()=>busy=false);
  }
  Widget tf(TextEditingController c,String label,{bool secret=false})=>Padding(padding:const EdgeInsets.only(bottom:12),child:TextField(controller:c,decoration:InputDecoration(labelText:label),obscureText:secret,autofillHints:const []));
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_)=>Scaffold(appBar:AppBar(title:const Text('Synchronizacja')),body:ListView(padding:const EdgeInsets.all(18),children:[
    Card(child:Padding(padding:const EdgeInsets.all(18),child:Row(children:[Icon(m.sync.connected?Icons.cloud_done:Icons.cloud_off,size:38,color:Theme.of(c).colorScheme.primary),const SizedBox(width:16),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(m.sync.state,style:Theme.of(c).textTheme.titleMedium),if(m.sync.lastSuccess!=null)Text('Ostatni cykl: ${stamp(m.sync.lastSuccess!)}')]))]))),
    const SizedBox(height:16),
    if(!m.sync.connected)...[
      const Text('Użyj dokładnie tego samego projektu i konta Firebase oraz osobnego hasła szyfrowania co w Personal Assistant 0.10 na Windows.'),
      const SizedBox(height:14),tf(project,'Project ID'),tf(key,'Web API Key'),tf(email,'E-mail Firebase'),tf(password,'Hasło Firebase',secret:true),tf(encryption,'Wspólne hasło szyfrowania',secret:true),
      CheckboxListTile(value:consent,onChanged:(v)=>setState(()=>consent=v??false),title:const Text('Zgadzam się na synchronizację zaszyfrowanych rekordów z moim projektem Firebase.')),
      FilledButton(onPressed:busy||!consent||m.sync.running?null:connect,child:Text(busy?'Łączenie…':'Połącz i synchronizuj')),
    ]else...[
      Text('Projekt: ${m.sync.config?['project']}\nKonto: ${m.sync.config?['email']}'),
      Card(child:ListTile(leading:const Icon(Icons.devices),title:const Text('Moje urządzenia'),subtitle:Text(m.sync.registryStatus),trailing:const Icon(Icons.chevron_right),onTap:m.sync.running?null:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>DevicesPage(model:m))))),

      const SizedBox(height:12),
      Card(child:SwitchListTile(title:const Text('Automatyczna synchronizacja'),subtitle:const Text('Wyłączenie nie usuwa danych i nie wylogowuje konta.'),value:m.sync.automatic,onChanged:m.sync.running?null:(v)=>safe(c,()=>m.sync.setAutomatic(v)))),
      if(m.sync.automatic)DropdownButtonFormField<int>(value:m.sync.intervalSeconds,decoration:const InputDecoration(labelText:'Sprawdzaj zmiany z innych urządzeń'),items:[for(final n in syncIntervals)DropdownMenuItem(value:n,child:Text(intervalLabel(n)))],onChanged:m.sync.running?null:(v){if(v!=null)safe(c,()=>m.sync.setInterval(v));}),
      if(m.sync.automatic)Card(child:SwitchListTile(title:const Text('Wysyłaj zaraz po zapisie'),subtitle:const Text('Wyłącz, aby łączyć zmiany w następnym cyklu i ograniczyć ruch.'),value:m.sync.pushImmediately,onChanged:m.sync.running?null:(v)=>safe(c,()=>m.sync.setImmediate(v)))),
      if(m.sync.retryAfter!=null&&m.sync.retryAfter!.isAfter(DateTime.now()))Padding(padding:const EdgeInsets.only(top:10),child:Text('Automatyczna ponowna próba: ${stamp(m.sync.retryAfter!)}')),
      const SizedBox(height:12),FilledButton.icon(onPressed:m.sync.running?null:()=>m.sync.sync(force:true),icon:const Icon(Icons.sync),label:const Text('Synchronizuj teraz')),

      OutlinedButton(onPressed:m.sync.running?null:() async{if(await confirm(c,'Odłączyć telefon?','Dane pozostaną lokalne. Ponownie użyj tego samego konta.')&&c.mounted)await safe(c,m.sync.disconnect);},child:const Text('Odłącz to urządzenie')),
    ],
    const SizedBox(height:14),
    FutureBuilder(future:m.store.queueStatus(),builder:(c,s){
      final counts=s.data;
      if(counts==null)return const SizedBox.shrink();
      return Card(child:Column(children:[
        ListTile(leading:const Icon(Icons.cloud_upload_outlined),title:const Text('Oczekujące rekordy'),trailing:Text('${counts['pending']}')),
        ListTile(leading:const Icon(Icons.sd_storage_outlined),title:const Text('Tylko lokalne'),subtitle:const Text('Rekordy nieobsługiwane przez protokół lub przekraczające limit'),trailing:Text('${counts['excluded']}')),
      ]));
    }),
    FutureBuilder(future:m.store.conflicts(),builder:(c,s)=>Card(child:ListTile(title:const Text('Konflikty synchronizacji'),subtitle:Text('${s.data?.length??0} wpisów do rozstrzygnięcia'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ConflictPage(model:m)))))),
    const Padding(padding:EdgeInsets.symmetric(vertical:14),child:Text('Domyślnie zmiany lokalne są wysyłane po zapisie, a telefon sprawdza aktualizacje co około 30 sekund podczas działania aplikacji. Możesz zmienić odstęp. Po błędzie sieci kolejne próby są stopniowo opóźniane. System może wstrzymać aplikację w tle. Zdjęcia, poczta, historia AI, ustawienia urządzenia i ścieżki lokalne nie są synchronizowane.')),
  ])));
}
class ConflictPage extends StatelessWidget{
  final Model model;const ConflictPage({super.key,required this.model});
  String show(dynamic raw){
    try{final v=jsonDecode(raw as String);if(v==null||v['purged']==true)return 'Trwale usunięto / brak wpisu';if(v['deleted']==true)return 'W koszu\n${const JsonEncoder.withIndent('  ').convert(v['data'])}';return const JsonEncoder.withIndent('  ').convert(v['data']);}catch(_){return 'Nieprawidłowy wpis';}
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:model,builder:(c,_)=>Scaffold(appBar:AppBar(title:const Text('Konflikty')),body:FutureBuilder(future:model.store.conflicts(),builder:(c,s){
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final rows=s.data!;if(rows.isEmpty)return const Center(child:Text('Brak konfliktów.'));
    return ListView(padding:const EdgeInsets.all(16),children:[for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Wersja na telefonie',style:TextStyle(fontWeight:FontWeight.bold)),SelectableText(show(r['local'])),
      const Divider(),const Text('Wersja w chmurze',style:TextStyle(fontWeight:FontWeight.bold)),SelectableText(show(r['cloud'])),const SizedBox(height:10),
      if(r['choice']!='')Text('Zapisany wybór: ${r['choice']=='local'?'telefon':'chmura'}'),
      Wrap(spacing:8,children:[FilledButton(onPressed:model.sync.running?null:() async{await model.store.choose(r['id'] as String,'local');await model.sync.sync(force:true);await model.reload();},child:const Text('Zachowaj telefon')),OutlinedButton(onPressed:model.sync.running?null:() async{await model.store.choose(r['id'] as String,'cloud');await model.sync.sync(force:true);await model.reload();},child:const Text('Zachowaj chmurę'))])
    ])))]);
  })));
}
class PrivacyPage extends StatelessWidget{
  final Model model;const PrivacyPage({super.key,required this.model});
  Future<void> chooseTime(BuildContext c,bool start) async{
    final current=start?model.quietStart:model.quietEnd;
    final value=await showTimePicker(context:c,initialTime:TimeOfDay(hour:current~/60,minute:current%60),builder:(c,child)=>MediaQuery(data:MediaQuery.of(c).copyWith(alwaysUse24HourFormat:true),child:child!));
    if(value==null)return;final minute=value.hour*60+value.minute;
    if(start){model.quietStart=minute;}else{model.quietEnd=minute;}
    await model.change(start?'quiet_start':'quiet_end',minute);
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:model,builder:(c,_)=>Scaffold(appBar:AppBar(title:const Text('Powiadomienia i prywatność')),body:ListView(padding:const EdgeInsets.all(16),children:[
    Card(child:SwitchListTile(value:model.notifications,title:const Text('Powiadomienia systemowe'),subtitle:const Text('Telefon może poprosić o zgodę. Terminy są przybliżone przy oszczędzaniu baterii.'),onChanged:(v) async{
      model.notifications=v;await model.change('notifications',v);
      if(v){await safe(c,()async{await native('permission');await model.publishNative(force:true);});}
    })),
    Card(child:SwitchListTile(value:model.privacy,title:const Text('Tryb prywatności'),subtitle:const Text('Ukrywa kwoty i treści powiadomień. Android blokuje zrzuty; iOS zasłania podgląd po opuszczeniu aplikacji.'),onChanged:(v) async{model.privacy=v;await model.change('privacy',v);})),
    Card(child:SwitchListTile(value:model.notificationPrivate,title:const Text('Ukrywaj tytuły powiadomień'),subtitle:const Text('Pokazuj ogólną informację zamiast tytułu wpisu. PIN / biometria i tryb prywatności wymuszają ukrycie.'),onChanged:(v)async{model.notificationPrivate=v;await model.change('notification_private',v);})),
    Card(child:SwitchListTile(value:model.notificationSilent,title:const Text('Powiadomienia bez dźwięku'),subtitle:const Text('Ustawienia systemowego kanału Android lub iOS mogą mieć pierwszeństwo.'),onChanged:(v)async{model.notificationSilent=v;await model.change('notification_silent',v);})),
    Card(child:Column(children:[
      SwitchListTile(value:model.quietEnabled,title:const Text('Godziny ciszy'),subtitle:const Text('Planowane przypomnienia w tym przedziale przesuń na koniec ciszy.'),onChanged:(v)async{model.quietEnabled=v;await model.change('quiet_enabled',v);}),
      if(model.quietEnabled)...[
        ListTile(title:const Text('Od'),trailing:Text(minuteLabel(model.quietStart)),onTap:()=>chooseTime(c,true)),
        ListTile(title:const Text('Do'),trailing:Text(minuteLabel(model.quietEnd)),onTap:()=>chooseTime(c,false)),
        if(model.quietStart==model.quietEnd)const Padding(padding:EdgeInsets.all(12),child:Text('Jednakowe godziny oznaczają brak przesunięcia.')),
        const Padding(padding:EdgeInsets.all(12),child:Text('Zmienia tylko planowany czas lokalnego powiadomienia, nie termin zadania. System może dostarczyć powiadomienie później.'))
      ]
    ])),
    Text('Moduły wysyłające powiadomienia',style:Theme.of(c).textTheme.titleLarge),
    for(final kind in notificationKinds)CheckboxListTile(value:model.reminderModules.contains(kind),title:Text(module(kind).title),subtitle:!model.enabled.contains(kind)?const Text('Moduł ukryty na urządzeniu'):null,onChanged:(v)async{
      final next=model.reminderModules.toSet();if(v==true){next.add(kind);}else{next.remove(kind);}model.reminderModules=notificationKinds.where(next.contains).toList();await model.change('reminder_modules',model.reminderModules);
    }),
    const Text('Wyłączenie powiadomień modułu nie usuwa przypomnień z listy wewnątrz aplikacji.'),
    OutlinedButton.icon(onPressed:!model.notifications?null:()async{final outcome=await testLocalNotification(model);if(c.mounted)message(c,outcome);},icon:const Icon(Icons.notifications_active_outlined),label:const Text('Wyślij powiadomienie testowe')),
    OutlinedButton.icon(onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>WidgetSettingsPage(model:model))),icon:const Icon(Icons.widgets_outlined),label:const Text('Ustawienia widżetów')),
  ])));
}
class BackupPage extends StatefulWidget{
  final Model model;const BackupPage({super.key,required this.model});
  @override State<BackupPage> createState()=>_BackupPageState();
}
class _BackupPageState extends State<BackupPage>{
  Model get m=>widget.model;bool busy=false;
  Future<void> operation(Future<void> Function() task) async{if(busy)return;setState(()=>busy=true);await safe(context,task);if(mounted)setState(()=>busy=false);}
  Future<void> restoreFile([File? file]) async{
    if(!await confirm(context,'Przywrócić kopię?','Zastąpi zawartość lokalną i odłączy synchronizację. Najpierw wyeksportuj aktualne dane. PIN i motyw pozostaną.'))return;
    if(!mounted)return;
    final password=await askSecret(context,'Odszyfruj kopię','Hasło kopii');if(password==null)return;
    final data=file==null?await m.files.selectBackup(password):await m.files.decodeBackup(file,password);
    if(data==null)return;
    await m.restore(data);if(mounted)message(context,'Przywrócono. Synchronizacja jest wyłączona.');
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_)=>Scaffold(appBar:AppBar(title:const Text('Kopie zapasowe')),body:ListView(padding:const EdgeInsets.all(18),children:[
    const Text('Kopie .pab mają szyfrowanie AES-256-GCM i zawierają rekordy, lokalne zdjęcia i skany, ale nie dane logowania. Zapisz hasło kopii osobno.'),
    const SizedBox(height:18),
    FilledButton.icon(onPressed:busy?null:()=>operation(() async{final secret=await askSecret(c,'Utwórz kopię','Hasło kopii',twice:true,hint:'Minimum 12 znaków.');if(secret==null)return;if(await m.files.export(secret)&&c.mounted)message(c,'Kopia zapisana.');}),icon:const Icon(Icons.download),label:const Text('Eksportuj kopię')),
    OutlinedButton.icon(onPressed:busy?null:()=>operation(()=>restoreFile()),icon:const Icon(Icons.upload_file),label:const Text('Importuj i przywróć')),
    const SizedBox(height:16),
    Card(child:SwitchListTile(value:m.autoBackup,title:const Text('Kopia automatyczna'),subtitle:const Text('Raz dziennie podczas pracy aplikacji. Zachowuje 3 ostatnie lokalne kopie.'),onChanged:busy?null:(v)=>operation(() async{
      if(v){final password=await askSecret(c,'Zabezpiecz kopie automatyczne','Hasło',twice:true,hint:'Minimum 12 znaków.');if(password==null)return;if(password.runes.length<12)throw const FormatException('Hasło jest zbyt krótkie.');await vault.write(key:'auto_backup_password',value:password);m.autoBackup=true;await m.runBackup(force:true);}
      else{await vault.delete(key:'auto_backup_password');m.autoBackup=false;}
      await m.reload();
    }))),
    if(m.backupStatus.isNotEmpty)Text(m.backupStatus),
    const SizedBox(height:10),
    FutureBuilder(future:m.files.autoDir,builder:(c,s){
      final files=s.data?.listSync().whereType<File>().where((f)=>f.path.endsWith('.pab')).toList()??[];files.sort((a,b)=>b.path.compareTo(a.path));
      return Column(children:[for(final file in files)Card(child:ListTile(title:Text(p.basename(file.path)),subtitle:const Text('Kopia lokalna'),trailing:const Icon(Icons.restore),onTap:busy?null:()=>operation(()=>restoreFile(file))))]);
    }),
    const Padding(padding:EdgeInsets.all(12),child:Text('Kopie automatyczne są w pamięci aplikacji i mogą zniknąć po jej odinstalowaniu. Ważne kopie eksportuj poza aplikację.')),
  ])));
}
class TrashPage extends StatelessWidget{
  final Model model;const TrashPage({super.key,required this.model});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:model,builder:(c,_)=>Scaffold(appBar:AppBar(title:const Text('Kosz')),body:ListView(padding:const EdgeInsets.all(16),children:[if(model.all.every((e)=>!e.deleted))const Center(child:Text('Kosz jest pusty.')),for(final e in model.all.where((e)=>e.deleted))EntryTile(model:model,entry:e)])));
}
