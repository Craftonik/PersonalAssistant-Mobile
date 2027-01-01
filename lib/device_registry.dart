import 'dart:io';
import 'protocol.dart';
import 'sync.dart';

const registryVersion='0.7.0';
const heartbeatInterval=Duration(minutes:5);
String get platformLabel=>Platform.isIOS?'iPhone':Platform.isAndroid?'Android':'Flutter';
String deviceKey(String id)=>'device-v1:$id';
bool validDeviceId(String id)=>RegExp(r'^[0-9a-f]{32}$').hasMatch(id);
class DeviceRevoked implements Exception {
  const DeviceRevoked();
  @override String toString()=>'To urządzenie zostało odłączone. Zaloguj się ponownie, aby je świadomie zarejestrować.';
}
class DeviceInfo {
  final String id,name,platform,version,revision;
  final DateTime lastSeen;
  final bool revoked;
  const DeviceInfo(this.id,this.name,this.platform,this.version,this.lastSeen,this.revoked,this.revision);
  Json get payload=>{'v':1,'name':name,'platform':platform,'version':version,'last_seen':lastSeen.toUtc().toIso8601String()};
  factory DeviceInfo.parse(String id,Json data,bool revoked,String revision){
    final timestamp=data['last_seen'];
    final seen=timestamp is String?DateTime.tryParse(timestamp):null;
    if(!validDeviceId(id)||data.length!=5||data['v']!=1||data['name'] is! String||(data['name'] as String).trim().isEmpty||(data['name'] as String).length>80||
      !['Android','iPhone','Windows','PWA','Flutter'].contains(data['platform'])||data['version'] is! String||(data['version'] as String).length>30||seen==null||revision.isEmpty){
      throw const FormatException('Nieprawidłowy wpis urządzenia.');
    }
    return DeviceInfo(id,data['name'],data['platform'],data['version'],seen,revoked,revision);
  }
  bool get recentlyActive=>!revoked&&DateTime.now().difference(lastSeen).inSeconds>=-60&&DateTime.now().difference(lastSeen)<const Duration(minutes:10);
}
class DeviceRegistry {
  final Cloud cloud;
  DeviceRegistry(this.cloud);
  String get collection=>'${cloud.root}/users/${cloud.config['uid']}/devices';
  Future<DeviceInfo> _decode(Json doc) async {
    final id=(doc['name'] as String).split('/').last;
    if(!validDeviceId(id))throw const FormatException('Nieprawidłowy identyfikator urządzenia.');
    final fields=doc['fields'] as Map,flag=fields['revoked']['booleanValue'];
    if(flag is! bool)throw const FormatException('Nieprawidłowy stan urządzenia.');
    final data=await cloud.crypto.decrypt(deviceKey(id),fields['cipher']['stringValue'] as String,limit:4096);
    return DeviceInfo.parse(id,data,flag,doc['updateTime'] as String);
  }
  Future<DeviceInfo?> get(String id) async{
    if(!validDeviceId(id))throw const FormatException('Nieprawidłowy identyfikator urządzenia.');
    try{return await _decode(await cloud.call('$collection/$id'));}
    on ApiError catch(e){if(e.code==404)return null;rethrow;}
  }
  Future<List<DeviceInfo>> list() async{
    final out=<DeviceInfo>[];String? page;
    do{
      final r=await cloud.call(collection,args:{'pageSize':'100',if(page!=null&&page.isNotEmpty)'pageToken':page});
      for(final doc in (r['documents'] as List? ?? [])){out.add(await _decode(Map<String,dynamic>.from(doc as Map)));if(out.length>1000)throw const FormatException('Za dużo urządzeń.');}
      page=r['nextPageToken'] as String?;
    }while(page!=null&&page.isNotEmpty);
    out.sort((a,b)=>b.lastSeen.compareTo(a.lastSeen));return out;
  }
  Future<void> put(String id,Json payload,{required bool revoked,String? revision}) async{
    DeviceInfo.parse(id,payload,revoked,revision??'new');
    final fields={'cipher':{'stringValue':await cloud.crypto.encrypt(deviceKey(id),payload,limit:4096)},'revoked':{'booleanValue':revoked}};
    await cloud.call('${cloud.root}:commit',method:'POST',body:{'writes':[{'update':{'name':'$collection/$id','fields':fields},'currentDocument':revision==null?{'exists':false}:{'updateTime':revision}}]});
  }
  /// Missing registered IDs never regenerate silently. CAS prevents a heartbeat
  /// from overwriting a concurrently revoked entry.
  Future<void> heartbeat(String id,String name,{required bool enrolled}) async{
    final old=await get(id);
    if(old?.revoked==true||old==null&&enrolled)throw const DeviceRevoked();
    final now=DateTime.now().toUtc();
    if(old!=null&&old.name==name&&old.version==registryVersion&&now.difference(old.lastSeen)>=Duration.zero&&now.difference(old.lastSeen)<heartbeatInterval)return;
    final payload=DeviceInfo(id,name,platformLabel,registryVersion,now,false,'new').payload;
    try{await put(id,payload,revoked:false,revision:old?.revision);}
    on ApiError catch(e){
      if(!e.contention&&e.code!=403)rethrow;
      final current=await get(id);
      if(current?.revoked==true||current==null&&enrolled)throw const DeviceRevoked();
      // A concurrent heartbeat is harmless, but a missing document is not.
      if(current==null||current.name!=name)rethrow;
    }
  }
  Future<void> revoke(String id,String ownId) async{
    if(id==ownId)throw const FormatException('Użyj odłączenia bieżącego urządzenia w ustawieniach.');
    final old=await get(id);
    if(old==null)throw const FormatException('Urządzenie już niedostępne.');
    if(old.revoked)return;
    await put(id,old.payload,revoked:true,revision:old.revision);
  }
}
