import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

typedef Json = Map<String, dynamic>;
const kinds = {'event','reminder','task','note','contact','shopping','favorite','journal','payment','budget','budget_plan','budget_goal','study','vehicle','travel','work_shift'};
const refs = {'plan_id','legacy_id','birthday_contact'};
const maxBytes = 600000;
const purged = <String,dynamic>{'v':1,'purged':true};
final _keyPattern = RegExp(r'^(?:[0-9a-f]{32}|[0-9a-f]{64})$');

Object? sorted(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: sorted(value[k])};
  }
  if (value is List) return value.map(sorted).toList();
  return value;
}
String canonical(Object? v) => jsonEncode(sorted(v));
String digest(Object? v) => v == null ? '' : hash.sha256.convert(utf8.encode(canonical(v))).toString();
String newId() => randomBytes(16).map((b)=>b.toRadixString(16).padLeft(2,'0')).join();
List<int> randomBytes(int n) { final random = Random.secure(); return List.generate(n, (_) => random.nextInt(256)); }
String derived(List<Object?> p) => digest(p);
bool isPurged(Json? v) => v != null && v['v']==1 && v['purged']==true && v.length==2;
bool validKey(String key) => _keyPattern.hasMatch(key);
Json record(String kind, Json data, {bool deleted=false, Json links=const {}}) =>
    {'v':1,'kind':kind,'deleted':deleted,'data':data,'refs':links};
bool included(Json v) {
  if (isPurged(v)) return true;
  final d = v['data'] as Map;
  final k = v['kind'];
  bool web(dynamic x) => x is String && (x.startsWith('http://') || x.startsWith('https://'));
  if ((k=='note'||k=='journal') && RegExp(r'<img\b',caseSensitive:false).hasMatch((d['body_html']??'').toString())) return false;
  if (k=='favorite' && !web(d['target'])) return false;
  if ((k=='study'||k=='travel') && (d['target']??'')!='' && !web(d['target'])) return false;
  return utf8.encode(canonical(v)).length<=maxBytes;
}
void validateRecord(String key, Json v, {bool local=false}) {
  if (!validKey(key) || v['v']!=1) throw const FormatException('Nieprawidłowy identyfikator lub wersja wpisu.');
  if (isPurged(v)) return;
  if(v.length!=5 || !kinds.contains(v['kind']) || v['deleted'] is! bool || v['data'] is! Map || v['refs'] is! Map) {
    throw const FormatException('Niezgodny wpis.');
  }
  final d=v['data'] as Map;
  if(d['title'] is! String || d.keys.any((k)=>{'id','kind','sync_uid','_sync_refs',...refs}.contains(k)) || (!local && !included(v))) {
    throw const FormatException('Nieobsługiwane dane.');
  }
  for(final e in (v['refs'] as Map).entries) {
    if(!refs.contains(e.key)||e.value is! String||!validKey(e.value)) throw const FormatException('Nieprawidłowe powiązanie.');
  }
  if(v['kind']=='work_shift') {
    final day=d['work_day'];
    if(day is! String || key!=derived(['work_shift',day])) throw const FormatException('Niezgodny grafik.');
    final expected=shiftData(day,d['shift_type'] as String,(d['start']??'') as String,(d['finish']??'') as String,d['alert']==true,(d['lead']??0) as int,(d['body']??'').toString());
    for(final e in expected.entries) {
      if(d[e.key]!=e.value) throw const FormatException('Niezgodny format grafiku.');
    }
  }
}
String pad(int n)=>n.toString().padLeft(2,'0');
String dayStamp(DateTime d)=>'${d.year.toString().padLeft(4,'0')}-${pad(d.month)}-${pad(d.day)}';
String stamp(DateTime d)=>'${dayStamp(d)} ${pad(d.hour)}:${pad(d.minute)}';
DateTime? parseDate(dynamic s) {
  if(s is! String || s.length!=16) return null;
  final d=DateTime.tryParse(s);
  return d!=null&&stamp(d)==s ? d : null;
}
Json shiftData(String day,String type,String start,String finish,bool alert,int lead,String body) {
  final date=DateTime.tryParse(day);
  if(date==null||dayStamp(date)!=day||!{'Praca','Wolne','Urlop','L4'}.contains(type)) throw const FormatException('Niepoprawna data lub rodzaj zmiany.');
  if(type!='Praca') return {'title':type,'work_day':day,'date':'$day 00:00','category':'Grafik pracy','shift_type':type,'start':'','finish':'','minutes':0,'alert':false,'lead':0,'body':body};
  // UTC arithmetic matches desktop's naive wall-clock durations, including DST days.
  final a=parseDate('$day $start'), b=parseDate('$day $finish');
  if(a==null||b==null||start==finish) throw const FormatException('Wpisz różne godziny HH:mm.');
  final startMinutes=a.hour*60+a.minute, finishMinutes=b.hour*60+b.minute;
  final minutes=(finishMinutes-startMinutes+1440)%1440;
  final endDay=finishMinutes<startMinutes?dayStamp(DateTime(date.year,date.month,date.day+1)):day;
  return {'title':'Praca $start–$finish','work_day':day,'date':'$day $start','end':'$endDay $finish','category':'Grafik pracy','shift_type':type,'start':start,'finish':finish,'minutes':minutes,'alert':alert,'lead':max(0,lead),'body':body};
}
String modeFor(Json? local,Json? cloud,String base,{String choice='',String? localHash,String? cloudHash}) {
  final l=digest(local),r=digest(cloud);
  if(l==r) return 'same';
  if(l==localHash&&r==cloudHash&&{'local','cloud'}.contains(choice)) return choice=='local'?'push':'pull';
  if(l==base) return 'pull';
  if(r==base) return 'push';
  return 'conflict';
}

class Cipher {
  final String context;
  final SecretKey key;
  Cipher(this.context,this.key);
  static Future<Cipher> fromPassword(String project,String uid,String password) async {
    if(password.runes.length<12) throw const FormatException('Hasło szyfrowania: minimum 12 znaków.');
    final context='personal-assistant-sync-v1:$project:$uid';
    return fromContext(context,password,hash.sha256.convert(utf8.encode(context)).bytes);
  }
  static Future<Cipher> fromContext(String context,String password,List<int> salt) async {
    final k=await Pbkdf2(macAlgorithm:Hmac.sha256(),iterations:600000,bits:256).deriveKey(secretKey:SecretKey(utf8.encode(password)),nonce:salt);
    return Cipher(context,k);
  }
  Future<String> encrypt(String id,Object value,{int limit=maxBytes,List<int>? nonce}) async {
    final data=utf8.encode(canonical(value));
    if(data.length>limit) throw const FormatException('Wpis jest zbyt duży.');
    final iv=nonce??randomBytes(12);
    final box=await AesGcm.with256bits().encrypt(data,secretKey:key,nonce:iv,aad:utf8.encode('$context:$id'));
    return base64UrlEncode([...box.nonce,...box.cipherText,...box.mac.bytes]);
  }
  Future<Json> decrypt(String id,String data,{int limit=maxBytes}) async {
    try {
      final raw=base64Url.decode(data);
      if(raw.length<28||raw.length>limit+28) throw const FormatException();
      final box=SecretBox(raw.sublist(12,raw.length-16),nonce:raw.sublist(0,12),mac:Mac(raw.sublist(raw.length-16)));
      final bytes=await AesGcm.with256bits().decrypt(box,secretKey:key,aad:utf8.encode('$context:$id'));
      return Map<String,dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);
    } catch (_) { throw const FormatException('Nie można odszyfrować danych. Sprawdź wspólne hasło szyfrowania.'); }
  }
}

int quantityMilli(dynamic value){
  final raw=(value??'').toString().trim();
  if(raw.isEmpty)return 1000;
  final match=RegExp(r'^([0-9]+)(?:[.,]([0-9]{1,3}))?(?:\s*[A-Za-zĄĆĘŁŃÓŚŹŻąćęłńóśźż]+\.?(?:\s+[A-Za-zĄĆĘŁŃÓŚŹŻąćęłńóśźż]+\.?)*)?$').firstMatch(raw);
  if(match==null)throw const FormatException('Dla ceny podaj ilość liczbową, np. 2 szt. lub 0,5 kg.');
  final whole=int.tryParse(match[1]!)??1000001,frac=int.parse((match[2]??'').padRight(3,'0'));
  if(whole>1000000||whole*1000+frac<=0||whole*1000+frac>1000000000)throw const FormatException('Ilość musi być dodatnia i nie większa niż 1 000 000.');
  return whole*1000+frac;
}
double? shoppingCost(Json d){
  final price=d['unit_price'];if(price is! num||!price.isFinite||price<0||price>100000000)return null;
  try{
    final cents=BigInt.from((price*100).round());
    return ((cents*BigInt.from(quantityMilli(d['quantity']))+BigInt.from(500))~/BigInt.from(1000)).toDouble()/100;
  }catch(_){return null;}
}
