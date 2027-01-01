import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'device.dart';
import 'model.dart';
import 'runtime_policy.dart';

String _time(DateTime? t)=>t==null?'Brak':DateFormat('dd.MM.yyyy HH:mm:ss').format(t.toLocal());
String _yes(dynamic value)=>value==true?'Tak':value==false?'Nie':'Nieznane';
Future<String> testLocalNotification(Model m) async{
  if(!m.notifications)return 'Najpierw włącz powiadomienia systemowe w aplikacji.';
  try{
    final queued=await channel.invokeMethod<bool>('testNotification',{'silent':m.notificationSilent});
    return queued==true?'Powiadomienie testowe przekazano do systemu. Sprawdź, czy się pojawi.':'System nie zezwolił na powiadomienie testowe. Sprawdź uprawnienia telefonu.';
  }catch(_){return 'Test powiadomienia niedostępny w tym środowisku.';}
}
class DiagnosticsPage extends StatefulWidget{
  final Model model;
  const DiagnosticsPage({super.key,required this.model});
  @override State<DiagnosticsPage> createState()=>_DiagnosticsState();
}
class _DiagnosticsState extends State<DiagnosticsPage>{
  Model get m=>widget.model;
  Map<String,int>? queue;
  Map<String,dynamic>? device;
  bool busy=false;
  String integrity='Nie sprawdzono',error='';
  int? photos;
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_)=>refresh());}
  Future<void> refresh({bool verify=false}) async{
    if(!mounted||busy||m.locked)return;
    setState((){busy=true;error='';});
    Map<String,int>? counts;Map<String,dynamic>? status;int? photoCount;String? check;
    try{
      counts=await m.store.queueStatus();
      photoCount=(await m.store.photoRows()).length;
      if(verify)check=await m.store.quickCheck()?'OK':'Wykryto problem. Zapisz kopię, nie usuwaj bazy.';
    }catch(_){if(verify)check='Nie udało się sprawdzić';if(mounted)error='Nie można odczytać pełnych danych lokalnych.';}
    try{status=await channel.invokeMapMethod<String,dynamic>('diagnostics');}catch(_){}
    if(mounted)setState((){queue=counts;photos=photoCount;device=status;if(check!=null)integrity=check;busy=false;});
  }
  String stat(String key)=>queue==null?'—':'${queue![key]??0}';
  String get coarseOutcome=>m.sync.lastOutcome;
  List<String> report(){
    final safe=<String>[
      'Personal Assistant Mobile ${m.updates.version}',
      'Platforma: ${Platform.isIOS?'iOS':Platform.isAndroid?'Android':'Inna'}',
      'Synchronizacja: ${m.sync.connected?'skonfigurowana':'lokalna'}',
      'Automat: ${_yes(m.sync.automatic)}, ${intervalLabel(m.sync.intervalSeconds)}',
      'Natychmiast po zapisie: ${_yes(m.sync.pushImmediately)}',
      'Ostatni wynik: $coarseOutcome', 'Ostatnia synchronizacja: ${_time(m.sync.lastSuccess)}',
      'Ostatni cykl (ms): ${m.sync.lastDurationMs??'brak'}',
      'Oczekujące: ${stat('pending')}; konflikty: ${stat('conflicts')}; lokalne: ${stat('excluded')}',
      'Wpisy aktywne: ${m.active.length}; skany: ${m.scans.length}; zdjęcia: ${photos??'brak'}',
      'SQLite quick_check: $integrity',
      'Powiadomienia w aplikacji: ${_yes(m.notifications)}',
      'Uprawnienie systemowe: ${_yes(device?['permission'])}',
      'Tryb oszczędzania systemu: ${_yes(device?['lowPower'])}',
      'Kopia automatyczna: ${_yes(m.autoBackup)}',
    ];
    return safe;
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_)=>Scaffold(
    appBar:AppBar(title:const Text('Diagnostyka'),actions:[IconButton(tooltip:'Odśwież',onPressed:busy?null:()=>refresh(),icon:const Icon(Icons.refresh))]),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      if(busy)const LinearProgressIndicator(),
      if(error.isNotEmpty)Text(error,style:TextStyle(color:Theme.of(c).colorScheme.error)),
      _section('Synchronizacja',[
        _line('Połączenie',m.sync.connected?'Skonfigurowane':'Tryb lokalny'),
        _line('Tryb',m.sync.automatic?intervalLabel(m.sync.intervalSeconds):'Tylko ręcznie'),
        _line('Natychmiast po zapisie',_yes(m.sync.pushImmediately)),
        _line('Ostatni wynik',coarseOutcome),
        _line('Ostatni udany cykl',_time(m.sync.lastSuccess)),
        _line('Czas ostatniego cyklu',m.sync.lastDurationMs==null?'—':'${m.sync.lastDurationMs} ms'),
        _line('Ponowna próba',_time(m.sync.retryAfter)),
        _line('Oczekujące / konflikty',m.privacy?'Ukryte':'${stat('pending')} / ${stat('conflicts')}'),
        _line('Rekordy tylko lokalne',m.privacy?'Ukryte':stat('excluded')),
        FilledButton.icon(onPressed:m.sync.running||!m.sync.connected||busy?null:()async{await m.sync.sync(force:true);await refresh();},icon:const Icon(Icons.sync),label:const Text('Synchronizuj i sprawdź'))
      ]),
      _section('Dane lokalne',[
        _line('Aktywne wpisy',m.privacy?'Ukryte':'${m.active.length}'),
        _line('Skany / zdjęcia',m.privacy?'Ukryte':'${m.scans.length} / ${photos??'—'}'),
        _line('Sprawdzenie SQLite',integrity),
        _line('Kopie automatyczne',m.autoBackup?'Włączone':'Wyłączone'),
        if(m.backupStatus.isNotEmpty)_line('Kopie',m.backupStatus),
        OutlinedButton.icon(onPressed:busy||m.sync.running||m.maintenanceRunning?null:()=>refresh(verify:true),icon:const Icon(Icons.fact_check_outlined),label:const Text('Sprawdź spójność bazy (odczyt)')),
      ]),
      _section('Telefon i powiadomienia',[
        _line('Oszczędzanie energii',_yes(device?['lowPower'])),
        if(Platform.isAndroid)_line('Sieć zweryfikowana przez system',_yes(device?['network'])),
        _line('Zgoda systemowa',_yes(device?['permission'])),
        if(Platform.isAndroid)_line('Kanał przypomnień',_yes(device?[m.notificationSilent?'silentChannel':'normalChannel'])),
        if(Platform.isIOS)_line('Dźwięk dozwolony w systemie',_yes(device?['soundAllowed'])),
        _line('Przypomnienia do przekazania',m.privacy?'Ukryte':'${m.pendingSystemReminders.length}'),
        _line(device?['pendingApproximate']==true?'Szacowane oczekujące':'Oczekujące w systemie',m.privacy?'Ukryte':'${device?['pending']??'—'}'),
        _line('Most urządzenia',m.nativeStatus),
        OutlinedButton.icon(onPressed:busy?null:()async{await m.publishNative(force:true);await refresh();},icon:const Icon(Icons.refresh),label:const Text('Odśwież widżety i przypomnienia')),
        OutlinedButton.icon(onPressed:busy||!m.notifications?null:()async{final result=await testLocalNotification(m);if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(result)));await refresh();},icon:const Icon(Icons.notifications_active_outlined),label:const Text('Powiadomienie testowe'))
      ]),
      OutlinedButton.icon(onPressed:busy||m.privacy?null:()async{await Clipboard.setData(ClipboardData(text:report().join('\n')));if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Skopiowano raport bez haseł, kont i treści wpisów.')));},icon:const Icon(Icons.copy),label:const Text('Kopiuj raport diagnostyczny')),
      const Padding(padding:EdgeInsets.all(8),child:Text('Raport nie zawiera haseł, identyfikatorów urządzeń, nazw kont ani treści wpisów. Nie wysyłamy go automatycznie. Sprawdzenie bazy nie naprawia ani nie usuwa danych.'))
    ])
  ));
  Widget _section(String title,List<Widget> children)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text(title,style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:8),...children])));
  Widget _line(String name,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:Text(name)),const SizedBox(width:8),Flexible(child:Text(value,textAlign:TextAlign.right,style:const TextStyle(fontWeight:FontWeight.w600)))]));
}
