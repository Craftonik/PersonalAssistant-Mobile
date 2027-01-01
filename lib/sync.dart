import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'protocol.dart';
import 'store.dart';
import 'device_registry.dart';
import 'runtime_policy.dart';

class ApiError implements Exception {
  final int code;
  final String reason;
  const ApiError(this.code,this.reason);
  bool get contention=>[409,412].contains(code)||{'FAILED_PRECONDITION','ABORTED','ALREADY_EXISTS'}.contains(reason);
  @override String toString()=>'Firebase: $code $reason';
}
class Remote {
  final Json value;
  final String version;
  const Remote(this.value,this.version);
}
class FirebaseApi {
  static Future<Json> request(Uri url,String method,{Json? body,String? token,bool form=false}) async {
    final req=http.Request(method,url)..headers['Accept']='application/json';
    if(token!=null) req.headers['Authorization']='Bearer $token';
    if(body!=null) {
      if(form) {req.bodyFields=body.map((k,v)=>MapEntry(k,v.toString()));}
      else {req.headers['Content-Type']='application/json';req.body=canonical(body);}
    }
    final client=http.Client();
    try {
      final result=await client.send(req).then(http.Response.fromStream).timeout(const Duration(seconds:20));
      dynamic decoded;
      try{decoded=jsonDecode(utf8.decode(result.bodyBytes));}catch(_){decoded={};}
      if(result.statusCode>=400) {
        final e=decoded is Map?decoded['error']:null;
        final reason=(e is Map?(e['status']??e['message']??'Błąd'):'Błąd').toString().replaceAll(RegExp(r'[^A-Za-z0-9_ -]'),'');
        throw ApiError(result.statusCode,reason.length>100?reason.substring(0,100):reason);
      }
      return Map<String,dynamic>.from(decoded as Map);
    } finally {client.close();}
  }
  static Future<Json> signIn(String project,String apiKey,String email,String password) async {
    if(!RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(project)||!RegExp(r'^[A-Za-z0-9_-]{20,100}$').hasMatch(apiKey)) throw const FormatException('Sprawdź Project ID i Web API Key.');
    final r=await request(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:signInWithPassword',{'key':apiKey}),'POST',body:{'email':email,'password':password,'returnSecureToken':true});
    final uid=r['localId'] as String;
    if(!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(uid)) throw const FormatException('Nieprawidłowy użytkownik.');
    return {'project':project,'api_key':apiKey,'email':email,'uid':uid,'refresh':r['refreshToken'],'token':r['idToken']};
  }
  static Future<Json> refresh(Json cfg) async {
    final r=await request(Uri.https('securetoken.googleapis.com','/v1/token',{'key':cfg['api_key'] as String}),'POST',body:{'grant_type':'refresh_token','refresh_token':cfg['refresh']},form:true);
    if(r['user_id']!=cfg['uid']) throw StateError('Niezgodność konta.');
    return r;
  }
}
class Cloud {
  final Json config;
  final Cipher crypto;
  String token;
  Cloud(this.config,this.crypto,this.token);
  String get root=>'projects/${config['project']}/databases/(default)/documents';
  String get collection=>'$root/users/${config['uid']}/records';
  Uri uri(String path,[Map<String,String>? args])=>Uri.https('firestore.googleapis.com','/v1/$path',args);
  Future<Json> call(String path,{Map<String,String>? args,String method='GET',Json? body})=>FirebaseApi.request(uri(path,args),method,body:body,token:token);
  Future<Remote?> get(String key) async{
    try{
      final r=await call('$collection/$key');
      final fields=r['fields'] as Map;
      final v=key=='_head'?{'nonce':fields['nonce']['stringValue']}:await crypto.decrypt(key,fields['cipher']['stringValue'] as String);
      return Remote(v,r['updateTime'] as String);
    } on ApiError catch(e) {if(e.code==404)return null;rethrow;}
  }
  Future<void> checkKey() async {
    var old=await get('_key');
    if(old==null){
      try {await put('_key',{'check':'personal-assistant-v1'},null);}
      on ApiError catch(e){if(!e.contention&&e.code!=400&&e.code!=403) rethrow;}
      old=await get('_key');
    }
    if(old==null||canonical(old.value)!=canonical({'check':'personal-assistant-v1'})) throw const FormatException('Nieprawidłowy klucz synchronizacji.');
  }
  Future<String> head() async=>(await get('_head'))?.value['nonce'] as String? ?? '';
  Future<Map<String,Remote>> all() async{
    final out=<String,Remote>{};String? page;
    do{
      final r=await call(collection,args:{'pageSize':'1000',if(page!=null&&page.isNotEmpty)'pageToken':page});
      for(final d in (r['documents'] as List? ?? [])) {
        final id=(d['name'] as String).split('/').last;
        if(id=='_key'||id=='_head') continue;
        final value=await crypto.decrypt(id,d['fields']['cipher']['stringValue'] as String);
        validateRecord(id,value);
        out[id]=Remote(value,d['updateTime'] as String);
      }
      page=r['nextPageToken'] as String?;
    }while(page!=null&&page.isNotEmpty);
    return out;
  }
  Future<void> put(String id,Json value,String? version) async {
    await call('$root:commit',method:'POST',body:{'writes':[
      {'update':{'name':'$collection/$id','fields':{'cipher':{'stringValue':await crypto.encrypt(id,value)}}},'currentDocument':version==null?{'exists':false}:{'updateTime':version}},
      {'update':{'name':'$collection/_head','fields':{'nonce':{'stringValue':newId()}}}}
    ]});
  }
}
class SyncEngine {
  final Store store;
  final FlutterSecureStorage vault;
  final void Function() changed;
  Json? config;
  Cloud? _cloud;
  DateTime? _expires;
  String? _lastHead;
  bool running=false,automatic=true,pushImmediately=true;
  int dataRevision=0;
  int? lastDurationMs;
  String lastOutcome='brak';
  int intervalSeconds=30,failures=0;
  DateTime? lastAttempt,retryAfter;
  bool get paused=>connected&&!automatic;
  bool get connected=>config!=null;
  String state='Offline · lokalnie';
  DateTime? lastSuccess;
  String registryStatus='Lista urządzeń wymaga połączenia.';
  DateTime? _registryRetry;
  String? get deviceId=>config?['device_id'] as String?;
  String get deviceName=>config?['device_name'] as String? ?? platformLabel;
  SyncEngine(this.store,this.vault,this.changed);
  Future<void> load() async{
    final s=await vault.read(key:'sync_config_v1');
    if(s!=null) config=Map<String,dynamic>.from(jsonDecode(s));
    automatic=await store.pref('sync_auto',true)==true;
    final interval=await store.pref('sync_interval',30);
    intervalSeconds=normalizedSyncInterval(interval);
    pushImmediately=await store.pref('sync_immediate',true)==true;
    final success=await store.pref('sync_success');
    lastSuccess=success is String?DateTime.tryParse(success):null;
    if(connected) state=automatic?'Połączono · oczekuje':'Synchronizacja wstrzymana';
  }
  Future<void> setAutomatic(bool value) async {
    if(running) throw StateError('Poczekaj na zakończenie synchronizacji.');
    final old=automatic;automatic=value;
    try{await store.setPref('sync_auto',value);}catch(_){automatic=old;rethrow;}
    state=value?'Połączono · oczekuje':'Synchronizacja wstrzymana';
    changed();
    if(value)await sync(force:true);
  }
  Future<void> setInterval(int seconds) async {
    if(!syncIntervals.contains(seconds))return;
    await store.setPref('sync_interval',seconds);
    intervalSeconds=seconds;changed();
  }
  Future<void> setImmediate(bool value) async {
    await store.setPref('sync_immediate',value);pushImmediately=value;changed();
  }
  Future<void> connect(String project,String apiKey,String email,String password,String encryption) async {
    if(running) throw StateError('Poczekaj na zakończenie synchronizacji.');
    running=true;changed();
    try{
      final cfg=await FirebaseApi.signIn(project.trim(),apiKey.trim(),email.trim(),password);
      final binding='${cfg['project']}:${cfg['uid']}';
      final prior=await store.pref('binding');
      if(prior!=null&&prior!=binding) throw StateError('Dane lokalne są przypisane do innego konta. Użyj tego samego konta.');
      final cipher=await Cipher.fromPassword(cfg['project'] as String,cfg['uid'] as String,encryption);
      final cloud=Cloud(cfg,cipher,cfg.remove('token') as String);
      await cloud.checkKey();
      cfg['encryption']=encryption;
      await store.setPref('binding',binding);
      await vault.write(key:'sync_config_v1',value:jsonEncode(cfg));
      config=cfg;_registryRetry=null;_cloud=cloud;_expires=DateTime.now().add(const Duration(minutes:50));_lastHead=null;lastAttempt=null;retryAfter=null;failures=0;state=automatic?'Połączono':'Synchronizacja wstrzymana';
    }finally{running=false;changed();}
  }
  Future<void> disconnect() async{
    if(running) throw StateError('Poczekaj na zakończenie synchronizacji.');
    await vault.delete(key:'sync_config_v1');
    config=null;registryStatus='Lista urządzeń wymaga połączenia.';_registryRetry=null;_cloud=null;_expires=null;_lastHead=null;lastSuccess=null;lastAttempt=null;retryAfter=null;failures=0;await store.setPref('sync_success',null);state='Offline · lokalnie';changed();
  }
  Future<Cloud> _session() async {
    final cfg=config!;
    if(_cloud!=null&&_expires!=null&&DateTime.now().isBefore(_expires!)) return _cloud!;
    final r=await FirebaseApi.refresh(cfg);
    final cipher=_cloud?.crypto??await Cipher.fromPassword(cfg['project'] as String,cfg['uid'] as String,cfg['encryption'] as String);
    cfg['refresh']=r['refresh_token'];
    await vault.write(key:'sync_config_v1',value:jsonEncode(cfg));
    final cloud=Cloud(cfg,cipher,r['id_token'] as String);
    await cloud.checkKey();
    _cloud=cloud;_expires=DateTime.now().add(const Duration(minutes:50));
    return cloud;
  }
  Future<bool> _registry(Cloud cloud,{bool force=false}) async {
    final cfg=config!;
    if(!force&&cfg['device_enrolled']!=true&&_registryRetry!=null&&DateTime.now().isBefore(_registryRetry!))return false;
    if(cfg['device_id']==null){
      cfg['device_id']=newId();cfg['device_name']=platformLabel;
      await vault.write(key:'sync_config_v1',value:jsonEncode(cfg));
    }
    final id=deviceId!;
    try{
      await DeviceRegistry(cloud).heartbeat(id,deviceName,enrolled:cfg['device_enrolled']==true);
      if(cfg['device_enrolled']!=true){
        cfg['device_enrolled']=true;
        await vault.write(key:'sync_config_v1',value:jsonEncode(cfg));
      }
      registryStatus='Rejestr urządzeń aktywny';_registryRetry=null;
      return true;
    }on ApiError catch(e){
      if(e.code==403&&cfg['device_enrolled']!=true){
        registryStatus='Zaktualizuj reguły Firestore, aby włączyć listę urządzeń.';
        _registryRetry=DateTime.now().add(const Duration(minutes:10));
        return false;
      }
      rethrow;
    }
  }
  Future<void> _revoked() async{
    // Do not silently renew a revoked ID. Clear local session; never delete organizer data.
    config=null;_cloud=null;_expires=null;_lastHead=null;_registryRetry=null;
    registryStatus='Odłączono to urządzenie.';
    state='Odłączono zdalnie · zaloguj się ponownie';
    try{await vault.delete(key:'sync_config_v1');}catch(_){
      state='Odłączono zdalnie · magazyn poświadczeń wymaga uwagi';
    }
  }
  Future<T> registryAction<T>(Future<T> Function(DeviceRegistry) action) async {
    if(!connected||running)throw StateError('Połącz się i poczekaj na zakończenie synchronizacji.');
    running=true;changed();
    try{
      final cloud=await _session();
      if(!await _registry(cloud,force:true))throw StateError(registryStatus);
      return await action(DeviceRegistry(cloud));
    }on DeviceRevoked{
      await _revoked();rethrow;
    }finally{running=false;changed();}
  }
  Future<List<DeviceInfo>> devices()=>registryAction((r)=>r.list());
  Future<void> revokeDevice(String id)=>registryAction((r)=>r.revoke(id,deviceId!));
  Future<void> renameDevice(String name) async{
    name=name.trim();
    if(name.isEmpty||name.length>80)throw const FormatException('Nazwa musi mieć 1–80 znaków.');
    await registryAction((r) async{
      await r.heartbeat(deviceId!,name,enrolled:true);
      config!['device_name']=name;
      await vault.write(key:'sync_config_v1',value:jsonEncode(config));
    });
  }
  Future<void> sync({bool force=false,bool localChange=false}) async {
    final now=DateTime.now();
    if(!shouldPoll(connected:connected,running:running,automatic:automatic,force:force,localChange:localChange,immediate:pushImmediately,now:now,lastAttempt:lastAttempt,retryAfter:retryAfter,interval:intervalSeconds))return;
    final elapsed=Stopwatch()..start();
    lastAttempt=now;running=true;state='Synchronizowanie…';changed();
    try{
      final cloud=await _session();
      await _registry(cloud,force:force);
      final snap=await store.snapshot();
      final local=snap.records;
      final dirty=local.entries.any((e)=>included(e.value)&&digest(e.value)!=(snap.base[e.key]??''));
      final head=await cloud.head();
      final reconcile=force||dirty||snap.conflicts.isNotEmpty||_lastHead==null||_lastHead!=head;
      if(reconcile){
        final remote=await cloud.all();
        final allKeys={...local.keys,...remote.keys}.toList()..sort();
        for(final key in allKeys){
          final l=local[key],r=remote[key]?.value;
          if(l!=null&&r!=null&&!isPurged(l)&&!isPurged(r)&&l['kind']!=r['kind']) throw StateError('Niezgodny typ wpisu.');
        }
        var writes=0, deferred=false;
        for(final key in allKeys){
          final l=local[key],r=remote[key]?.value;
          if(l!=null&&!included(l))continue;
          final base=snap.base[key]??'';
          final conflict=snap.conflicts[key];
          var mode=modeFor(l,r,base,choice:conflict?['choice'] as String? ?? '',localHash:conflict==null?null:digest(jsonDecode(conflict['local'] as String)),cloudHash:conflict==null?null:digest(jsonDecode(conflict['cloud'] as String)));
          if(r==null&&base.isNotEmpty&&l!=null)mode='push';
          if(mode=='push'){
            if(writes>=100){deferred=true;continue;}
            // If a conflict choice selected a now-missing local, represent deletion explicitly.
            final v=l??purged;
            try{await cloud.put(key,v,remote[key]?.version);}
            on ApiError catch(e){if(e.contention){deferred=true;continue;}rethrow;}
            writes++;
            if(!await store.apply(key,l==null?'pull':'base',l,v)){deferred=true;}else if(l==null){dataRevision++;}
          }else if(mode=='pull'){
            if(r!=null){if(!await store.apply(key,'pull',l,r)){deferred=true;}else if(digest(l)!=digest(r)){dataRevision++;}}
          }else if(mode=='same'){
            if(l!=null&&(base!=digest(l)||conflict!=null))await store.apply(key,'base',l,l);
          }else{
            if(!await store.apply(key,'conflict',l,r))deferred=true;
          }
        }
        _lastHead=deferred?null:head;
      }
      final queue=reconcile?await store.queueStatus():<String,int>{},n=queue['conflicts']??0,pending=queue['pending']??0;
      lastSuccess=DateTime.now();
      await store.setPref('sync_success',lastSuccess!.toIso8601String());
      retryAfter=null;failures=0;lastOutcome=n>0?'konflikty':pending>0?'oczekujące':'ok';
      state=n>0?'Konflikty: $n':pending>0?'Oczekujące rekordy: $pending':automatic?'Zsynchronizowano':'Zsynchronizowano ręcznie · automat wyłączony';
    }on DeviceRevoked{
      lastOutcome='odłączono';await _revoked();
    }catch(e){
      lastOutcome=e is ApiError?'błąd Firebase (${e.code})':e is FormatException||e is StateError?'błąd danych':'błąd połączenia';
      if(e is ApiError){if(e.code==401)_expires=null;state=e.toString();}
      else if(e is FormatException||e is StateError){state=e.toString();}
      else {state='Brak połączenia · dane lokalne';}
      _lastHead=null;
      failures++;
      final seconds=e is ApiError&&(e.code==429||e.reason=='RESOURCE_EXHAUSTED')?300:[15,30,60,120,300][(failures-1).clamp(0,4).toInt()];
      retryAfter=DateTime.now().add(Duration(seconds:seconds));
    }finally{elapsed.stop();lastDurationMs=elapsed.elapsedMilliseconds;running=false;changed();}
  }
}
