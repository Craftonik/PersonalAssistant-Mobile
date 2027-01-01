import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'protocol.dart';
import 'store.dart';
import 'sync.dart';
import 'device.dart';
import 'recurrence.dart';
import 'scan_data.dart';
import 'update_service.dart';
import 'runtime_policy.dart';

class Module {
  final String kind,title;
  final IconData icon;
  final Color color;
  const Module(this.kind,this.title,this.icon,this.color);
}
const modules=[
  Module('event','Kalendarz',Icons.calendar_month_rounded,Color(0xff2678f5)),
  Module('task','Zadania',Icons.check_circle_rounded,Color(0xff20b478)),
  Module('note','Notatki',Icons.sticky_note_2_rounded,Color(0xffec9c15)),
  Module('budget','Budżet',Icons.account_balance_wallet_rounded,Color(0xff24a77b)),
  Module('payment','Płatności',Icons.credit_card_rounded,Color(0xff795cf4)),
  Module('work_shift','Grafik pracy',Icons.date_range_rounded,Color(0xff6374e7)),
  Module('reminder','Przypomnienia',Icons.notifications_active_rounded,Color(0xffe5a317)),
  Module('scan','Skaner',Icons.document_scanner_rounded,Color(0xff267bb5)),
  Module('budget_goal','Oszczędności',Icons.savings_rounded,Color(0xffd85495)),
  Module('shopping','Lista zakupów',Icons.shopping_cart_rounded,Color(0xff13a99e)),
  Module('study','Studia',Icons.school_rounded,Color(0xff8863f0)),
  Module('vehicle','Pojazdy',Icons.directions_car_rounded,Color(0xffdc6557)),
  Module('travel','Podróże',Icons.flight_takeoff_rounded,Color(0xff259bc9)),
  Module('contact','Kontakty',Icons.contacts_rounded,Color(0xff4193b2)),
  Module('journal','Dziennik',Icons.book_rounded,Color(0xffba70d5)),
  Module('favorite','Zakładki',Icons.bookmark_rounded,Color(0xffe078b2)),
  Module('budget_plan','Stałe opłaty',Icons.event_repeat_rounded,Color(0xff9958c8)),
  Module('mail','E-mail',Icons.mail_rounded,Color(0xff7765e8)),
  Module('ai','Asystent AI',Icons.smart_toy_rounded,Color(0xff497eec)),
];
Module module(String kind)=>modules.firstWhere((m)=>m.kind==kind,orElse:()=>Module(kind,kind,Icons.description,Colors.blueGrey));
String dateLabel(dynamic d)=>d is String&&d.isNotEmpty?d:'Bez terminu';
String money(num n)=>NumberFormat.currency(locale:'pl_PL',symbol:'zł',decimalDigits:2).format(n);
bool done(Entry e)=>['Gotowe','Opłacone','Zatwierdzona'].contains(e.data['status']);
DateTime? due(Entry e){
  final d=e.data;
  if(e.deleted||done(e)||d['alert']!=true||d['notified']==true)return null;
  final snooze=parseDate(d['snooze']);if(snooze!=null)return snooze;
  final date=parseDate(d['date']);
  return date?.subtract(Duration(minutes:d['lead'] is num?(d['lead'] as num).toInt():0));
}
DateTime advance(DateTime a,String repeat,int anchor){
  if(repeat=='Codziennie'||repeat=='Co tydzień')return DateTime(a.year,a.month,a.day+(repeat=='Codziennie'?1:7),a.hour,a.minute);
  final m=DateTime(a.year,a.month+(repeat=='Co rok'?12:1),1);
  final last=DateTime(m.year,m.month+1,0).day;
  return DateTime(m.year,m.month,anchor.clamp(1,last).toInt(),a.hour,a.minute);
}
class Model extends ChangeNotifier {
  final Store store;
  final Security security;
  final DeviceFiles files;
  late final SyncEngine sync;
  late final UpdateService updates;
  List<Entry> all=[];
  List<ScanDocument> scans=[];
  List<String> enabled=modules.map((m)=>m.kind).toList();
  List<String> favorites=[];
  ThemeMode theme=ThemeMode.system;
  bool privacy=false,locked=false,notifications=false,autoBackup=false,widgetPrivate=true;
  String name='',backupStatus='',planStatus='';
  List<String> reminderModules=notificationKinds.toList(),widgetKinds=widgetNames.keys.toList();
  bool notificationPrivate=false,notificationSilent=false,quietEnabled=false,dashboardWidgets=false;
  int quietStart=22*60,quietEnd=6*60,widgetRows=4;
  DateTime? lastLocalMaintenance,lastBackupCheck;
  String? _lastNativePayload,_backupDay;
  String nativeStatus='Nie sprawdzono';
  bool _foreground=true,_maintaining=false,_disposed=false,_pendingPush=false,_reloadAgain=false;
  int _seenSyncRevision=0;
  Future<void>? _reloadTask;
  bool get foreground=>_foreground;
  bool get maintenanceRunning=>_maintaining;

  int accent=0xff2464ec;
  DateTime? paused;
  Timer? _timer,_debounce;
  bool _publishing=false,_rerun=false,_forcePublish=false,_autoBusy=false,_restoring=false,_generating=false;
  Model(this.store,this.security):files=DeviceFiles(store) {
    updates=UpdateService(store);updates.addListener(notifyListeners);
    sync=SyncEngine(store,vault,_onSyncChanged);
  }
  Future<void> init() async {
    await security.load();locked=security.mode!='none';
    enabled=List<String>.from(await store.pref('modules',enabled));
    if(await store.pref('scan_module_introduced',false)!=true){
      if(!enabled.contains('scan'))enabled.add('scan');
      await store.setPref('modules',enabled);await store.setPref('scan_module_introduced',true);
    }
    favorites=List<String>.from(await store.pref('favorites',[]));
    theme=ThemeMode.values[(await store.pref('theme',0) as int).clamp(0,2).toInt()];
    privacy=await store.pref('privacy',false);widgetPrivate=await store.pref('widget_private',true);
    notifications=await store.pref('notifications',false);name=await store.pref('name','');
    reminderModules=selection(await store.pref('reminder_modules'),notificationKinds);
    widgetKinds=selection(await store.pref('widget_kinds'),widgetNames.keys);
    notificationPrivate=await store.pref('notification_private',false)==true;
    notificationSilent=await store.pref('notification_silent',false)==true;
    quietEnabled=await store.pref('quiet_enabled',false)==true;
    quietStart=validMinute(await store.pref('quiet_start'),22*60);
    quietEnd=validMinute(await store.pref('quiet_end'),6*60);
    final rows=await store.pref('widget_rows',4);widgetRows=rows==2?2:4;
    dashboardWidgets=await store.pref('dashboard_widgets',false)==true;

    accent=await store.pref('accent',0xff2464ec);
    autoBackup=await vault.read(key:'auto_backup_password')!=null;
    await sync.load();await updates.load();await reload();
    if(!locked)unawaited(updates.check(notify:notifications));
    _startTimer();
    unawaited(maintenance(forceLocal:true));
  }
  void _notify(){if(!_disposed)notifyListeners();}
  void _startTimer(){
    _timer?.cancel();
    if(_foreground&&!_disposed)_timer=Timer.periodic(const Duration(seconds:15),(_){unawaited(maintenance());});
  }
  void _onSyncChanged(){
    _notify();
    if(_disposed||sync.running||_restoring||!_foreground)return;
    if(sync.dataRevision!=_seenSyncRevision&&!_maintaining)unawaited(maintenance(skipSync:true,forceLocal:true));
    if(_pendingPush&&sync.automatic&&sync.pushImmediately)_armPush();
  }
  void queueSync(){
    _pendingPush=true;
    if(sync.automatic&&sync.pushImmediately&&_foreground)_armPush();
  }
  void _armPush(){
    _debounce?.cancel();
    if(!_foreground||_disposed||_restoring||!sync.automatic||!sync.pushImmediately)return;
    _debounce=Timer(const Duration(milliseconds:1500),(){
      if(!_foreground||_restoring||_disposed||sync.running)return;
      // Backoff is respected; the regular foreground cycle retries durable local records.
      _pendingPush=false;unawaited(sync.sync(localChange:true));
    });
  }
  Future<void> refreshPlans() async {
    if(_restoring||_generating||sync.running||_disposed)return;
    _generating=true;
    try{
      final result=await store.generateDue(DateTime.now());
      final newStatus=result.invalid>0?'Nieprawidłowe plany opłat: ${result.invalid}':'';
      final changed=planStatus!=newStatus;planStatus=newStatus;
      if(result.writes.isNotEmpty){await reload();queueSync();}
      else if(changed){_notify();}
    }catch(_){planStatus='Nie udało się przeliczyć stałych opłat';_notify();}
    finally{_generating=false;}
  }
  Future<void> maintenance({bool forceLocal=false,bool skipSync=false}) async {
    if(_restoring||_maintaining||!_foreground||_disposed)return;
    _maintaining=true;
    try{
      if(!skipSync)await sync.sync();
      if(!_foreground||_restoring||_disposed)return;
      final dataChanged=_seenSyncRevision!=sync.dataRevision;
      if(dataChanged){
        final revision=sync.dataRevision;
        await reload();_seenSyncRevision=revision;
      }
      if(!_foreground||_restoring||_disposed)return;
      final now=DateTime.now();
      final previous=lastLocalMaintenance;
      if(forceLocal||dataChanged||previous==null||now.difference(previous).isNegative||now.difference(previous)>=const Duration(minutes:1)){
        lastLocalMaintenance=now;
        if(planStatus.isNotEmpty||items('budget_plan').any((e)=>planMayNeedWork(e.value,now)))await refreshPlans();
        if(!_foreground||_disposed||_restoring)return;
        // Date/badge changes still update without re-reading every row.
        _notify();unawaited(publishNative());
      }
      if(_foreground&&!_disposed)await runBackup();
    }catch(_){nativeStatus='Nie ukończono lokalnego odświeżenia';_notify();}
    finally{
      _maintaining=false;
      // Timer or the next explicit refresh retries if a local operation failed.
    }
  }
  Future<void> reload() {
    if(_disposed)return Future.value();
    final pending=_reloadTask;
    if(pending!=null){_reloadAgain=true;return pending;}
    final c=Completer<void>();_reloadTask=c.future;
    unawaited(() async{
      try{
        do{
          _reloadAgain=false;
          final entries=await store.entries(),documents=await store.scans();
          if(_disposed)break;
          entries.sort((a,b)=>(a.data['date']??'9999').toString().compareTo((b.data['date']??'9999').toString()));
          all=entries;scans=documents;
          _notify();unawaited(publishNative());
        }while(_reloadAgain&&!_disposed);
        c.complete();
      }catch(e,s){c.completeError(e,s);}
      finally{_reloadTask=null;}
    }());
    return c.future;
  }
  List<Entry> get active=>all.where((e)=>!e.deleted).toList();
  List<Entry> items(String k)=>active.where((e)=>e.kind==k).toList();
  List<Entry> get visible=>active.where((e)=>enabled.contains(e.kind)).toList();
  List<Entry> get upcoming=>visible.where((e)=>!done(e)&&parseDate(e.data['date'])!=null&&parseDate(e.data['date'])!.isAfter(DateTime.now().subtract(const Duration(days:1)))).toList();
  Future<void> change(String key,dynamic val) async {
    await store.setPref(key,val);_notify();unawaited(publishNative());
  }
  Future<void> save(String id,Json value,{Entry? expected,bool compare=false}) async{
    if(_restoring)throw StateError('Trwa przywracanie danych.');
    await store.save(id,value,expected:expected?.value,compare:compare);
    await reload();if(value['kind']=='budget_plan'&&!sync.running)await refreshPlans();queueSync();
  }
  Future<String> saveScan(String path,Json data) async {
    if(_restoring)throw StateError('Trwa przywracanie danych.');
    final id=await files.saveScan(path,data);
    await reload();return id;
  }
  Future<void> editScan(ScanDocument scan,Json data) async{
    if(_restoring)throw StateError('Trwa przywracanie danych.');
    await store.updateScan(scan.id,canonical(scan.data),data);await reload();
  }
  Future<void> approveScan(ScanDocument scan) async{
    if(_restoring)throw StateError('Trwa przywracanie danych.');
    await store.approveScanExpense(scan.id,scan.data);await reload();queueSync();
  }
  Future<void> deleteScan(ScanDocument scan) async{
    if(_restoring)throw StateError('Trwa przywracanie danych.');
    await files.deleteScan(scan.id);await reload();
  }
  Future<void> toggleDone(Entry e) async{
    final d=e.data,was=done(e);
    if(e.kind=='budget'){
      final income=d['flow']=='Przychód';
      d['status']=was?(income?'Do zatwierdzenia':'Do zapłaty'):(income?'Zatwierdzona':'Opłacone');
    }else{
      d['status']=was?(e.kind=='payment'?'Do zapłaty':e.kind=='shopping'?'Do kupienia':'Do zrobienia'):e.kind=='payment'?'Opłacone':'Gotowe';
    }
    await save(e.id,record(e.kind,d,links:e.links),expected:e,compare:true);
  }
  Future<void> togglePlan(Entry e) async{
    if(e.kind!='budget_plan'||e.deleted)throw StateError('Brak aktywnej reguły.');
    final d=e.data;
    if(d['active']==true){
      d['active']=false;
    }else{
      final start=parseWall(d['next']),repeat=d['repeat'];
      if(start==null||repeat is! String||!paymentRepeats.contains(repeat))throw const FormatException('Najpierw popraw regułę.');
      final anchor=d['anchor'] is int?d['anchor'] as int:start.day;
      var next=start;
      final now=wallClock(DateTime.now());
      while(next.isBefore(now)){next=nextWall(next,repeat,anchor);}
      final end=parseWallDay(d['end']);
      if(d['end']!=null&&d['end']!=''&&end==null||end!=null&&dayStamp(next).compareTo(dayStamp(end))>0)throw const FormatException('Termin końcowy minął. Najpierw zmień regułę.');
      d['next']=stamp(next);d['active']=true;
    }
    await save(e.id,record(e.kind,d,links:e.links),expected:e,compare:true);
  }
  Future<void> acknowledge(Entry e,{int snooze=0}) async{
    if(e.deleted||e.data['alert']!=true)throw StateError('To przypomnienie nie jest aktywne.');
    final d=e.data;
    if(snooze>0){
      if(snooze>10080)throw const FormatException('Odłóż najwyżej o 7 dni.');
      d['snooze']=stamp(DateTime.now().add(Duration(minutes:snooze)));d['notified']=false;
    }else{
      d.remove('snooze');
      final repeat=d['repeat']??'Nie',a=parseWall(d['date']);
      if(a!=null&&repeat is String&&paymentRepeats.contains(repeat)){
        final anchor=(d['repeat_day'] is int?d['repeat_day'] as int:a.day).clamp(1,31).toInt();
        d['repeat_day']=anchor;
        var next=nextWall(a,repeat,anchor);
        final now=wallClock(DateTime.now()),lead=d['lead'] is int?(d['lead'] as int).clamp(0,525600).toInt():0;
        while(!next.subtract(Duration(minutes:lead)).isAfter(now)){next=nextWall(next,repeat,anchor);}
        final end=parseWall(d['end']);if(end!=null)d['end']=stamp(end.add(next.difference(a)));
        d['date']=stamp(next);d['notified']=false;
      }else{d['notified']=true;}
    }
    await save(e.id,record(e.kind,d,links:e.links),expected:e,compare:true);
  }
  Future<void> setLocked(bool val) async {if(val)FocusManager.instance.primaryFocus?.unfocus();locked=val;_notify();await publishNative();if(!val)unawaited(updates.check(notify:notifications));}
  void background(){
    _foreground=false;_timer?.cancel();_debounce?.cancel();
    if(!security.authenticating)paused??=DateTime.now();
  }
  void resume(){
    if(!security.authenticating&&security.mode!='none'&&paused!=null&&DateTime.now().difference(paused!).inSeconds>=security.delay*60)unawaited(setLocked(true));
    paused=null;_foreground=true;_startTimer();
    if(_pendingPush&&sync.automatic&&sync.pushImmediately)_armPush();
    unawaited(maintenance(forceLocal:true));unawaited(publishNative(force:true));
    if(!locked)unawaited(updates.check(notify:notifications));
  }
  DateTime deliveryTime(Entry e)=>quietDelivery(due(e)!,enabled:quietEnabled,start:quietStart,end:quietEnd);
  List<Entry> get pendingSystemReminders=>notifications?visible.where((e)=>reminderModules.contains(e.kind)&&due(e)!=null).toList():[];
  Map<String,Json> widgetData(){
    final hidden=privacy||locked||security.mode!='none'||widgetPrivate;
    Json data(String key,String title,String subtitle,List<String> lines,bool available) => {
      'title':title,'subtitle':!widgetKinds.contains(key)?'Widżet wyłączony':!available?'Moduł wyłączony':hidden?'Podgląd chroniony':subtitle,
      'lines':!widgetKinds.contains(key)||!available?<String>[]:hidden?['Otwórz aplikację, aby zobaczyć dane']:lines.take(widgetRows).toList(),
    };
    final now=DateTime.now(),today=dayStamp(now),month=today.substring(0,7);
    final todayShift=items('work_shift').where((e)=>e.data['work_day']==today).toList();
    double balance=0;
    for(final e in active.where((e)=>['budget','payment'].contains(e.kind)&&done(e)&&(e.data['date']??'').toString().startsWith(month))){
      final a=(e.data['amount'] as num? ?? 0).toDouble();balance+=e.data['flow']=='Przychód'?a:-a;
    }
    final reminders=visible.where((e)=>due(e)!=null).toList()..sort((a,b)=>due(a)!.compareTo(due(b)!));
    final overdue=reminders.where((e)=>!due(e)!.isAfter(now)).length;
    final events=visible.where((e)=>e.kind=='event'&&(e.data['date']??'').toString().startsWith(today)).length;
    final tasks=visible.where((e)=>e.kind=='task'&&!done(e)).length;
    return {
      'agenda':data('agenda','Personal Assistant','Najbliższe terminy',upcoming.take(widgetRows).map((e)=>'${e.title} · ${e.data['date']}').toList(),true),
      'tasks':data('tasks','Zadania','Do wykonania',items('task').where((e)=>!done(e)).take(widgetRows).map((e)=>'○ ${e.title}').toList(),enabled.contains('task')),
      'shift':data('shift','Grafik pracy',today,todayShift.isEmpty?['Brak zmiany']:todayShift.map((e)=>e.title).toList(),enabled.contains('work_shift')),
      'shopping':data('shopping','Lista zakupów','Do kupienia',items('shopping').where((e)=>!done(e)).take(widgetRows).map((e)=>'○ ${e.title}').toList(),enabled.contains('shopping')),
      'budget':data('budget','Budżet',month,[money(balance),'Bilans zatwierdzonych wpisów'],enabled.contains('budget')),
      'reminders':data('reminders','Przypomnienia','$overdue do obsłużenia',reminders.isEmpty?['Brak przypomnień']:reminders.take(widgetRows).map((e)=>'${e.title} · ${stamp(due(e)!)}').toList(),true),
      'today':data('today','Mój dzień',today,['Wydarzenia: $events','Zadania: $tasks','Przypomnienia: $overdue'],true),
    };
  }
  Future<void> publishNative({bool force=false}) async {
    if(_disposed)return;
    if(_publishing){_rerun=true;_forcePublish=_forcePublish||force;return;}_publishing=true;
    try{
      do{
        _rerun=false;force=force||_forcePublish;_forcePublish=false;
        final hidden=privacy||locked||security.mode!='none';
        final privateNote=hidden||notificationPrivate;
        final alarms=pendingSystemReminders.map((e)=>{'id':e.id,'when':deliveryTime(e).millisecondsSinceEpoch,'logicalWhen':due(e)!.millisecondsSinceEpoch,'silent':notificationSilent,'title':privateNote?'Personal Assistant':e.title,'body':privateNote?'Masz przypomnienie':module(e.kind).title}).toList();
        alarms.sort((a,b)=>(a['id'] as String).compareTo(b['id'] as String));
        final occurrences=active.where((e)=>due(e)!=null).map((e)=>{'id':e.id,'when':due(e)!.millisecondsSinceEpoch}).toList()..sort((a,b)=>(a['id'] as String).compareTo(b['id'] as String));
        final payload={'secure':hidden,'widget':widgetData(),'alarms':alarms,'occurrences':occurrences};
        final signature=canonical(payload);
        if(force||signature!=_lastNativePayload){
          await channel.invokeMethod('update',{...payload,'force':force});
          _lastNativePayload=signature;nativeStatus='Ustawienia urządzenia przekazane';
        }
        force=false;
      }while(_rerun&&!_disposed);
    }catch(_){_lastNativePayload=null;nativeStatus='Nie udało się przekazać ustawień urządzenia';}
    finally{_publishing=false;}
  }
  Future<void> runBackup({bool force=false}) async{
    if(!autoBackup||_autoBusy||_restoring||_disposed||sync.running||_generating)return;
    final now=DateTime.now(),previous=lastBackupCheck;
    if(!force&&_backupDay==dayStamp(now))return;
    if(!force&&previous!=null&&dayStamp(previous)==dayStamp(now)&&!now.difference(previous).isNegative&&now.difference(previous)<const Duration(minutes:10))return;
    lastBackupCheck=now;_autoBusy=true;
    try{final created=await files.automaticBackup();_backupDay=dayStamp(now);backupStatus=created?'Kopia automatyczna zapisana':'Dzisiejsza kopia już istnieje';}
    catch(_){backupStatus='Nie udało się utworzyć kopii';}
    finally{_autoBusy=false;_notify();}
  }
  Future<void> restore(Json data) async{
    if(sync.running||_autoBusy||_generating||_maintaining)throw StateError('Poczekaj na zakończenie synchronizacji lub kopii.');
    _restoring=true;_debounce?.cancel();_pendingPush=false;
    try{await sync.disconnect();await files.restore(data);await reload();}finally{_restoring=false;}
  }
  Future<void> backupBeforeUpdate(String password) async {
    if(_autoBusy||_restoring||sync.running||_generating)throw StateError('Poczekaj na zakończenie synchronizacji lub kopii.');
    _autoBusy=true;
    try{await files.beforeUpdateBackup(password);backupStatus='Kopia przed aktualizacją zapisana';}
    finally{_autoBusy=false;notifyListeners();}
  }
  @override void dispose(){_disposed=true;_timer?.cancel();_debounce?.cancel();updates.removeListener(notifyListeners);updates.dispose();super.dispose();}
}
