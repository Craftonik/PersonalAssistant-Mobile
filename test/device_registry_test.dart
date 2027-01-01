import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/device_registry.dart';
import 'package:personal_assistant/protocol.dart';
import 'package:personal_assistant/sync.dart';

class FakeCloud extends Cloud {
  final Map<String,Json> docs={};
  int writes=0;
  FakeCloud(Cipher c):super({'project':'personal-assistant-test','uid':'test-user'},c,'fake');
  @override Future<Json> call(String path,{Map<String,String>? args,String method='GET',Json? body}) async {
    if(path.endsWith(':commit')){
      final w=(body!['writes'] as List).single as Map;
      final doc=Map<String,dynamic>.from(w['update'] as Map);
      final id=(doc['name'] as String).split('/').last, old=docs[id],pre=w['currentDocument'] as Map;
      if(pre['exists']==false&&old!=null||pre['updateTime']!=null&&old?['updateTime']!=pre['updateTime'])throw const ApiError(409,'ABORTED');
      if(old?['fields']['revoked']['booleanValue']==true)throw const ApiError(403,'PERMISSION_DENIED');
      docs[id]={...doc,'updateTime':'${++writes}'};
      return {};
    }
    if(args!=null)return {'documents':docs.values.toList()};
    final d=docs[path.split('/').last];
    if(d==null)throw const ApiError(404,'NOT_FOUND');
    return d;
  }
}
void main(){
  final vector=jsonDecode(File('pwa-tests/device-vector.json').readAsStringSync()) as Map;
  test('Windows encrypted device vector and domain separation',()async{
    final c=await Cipher.fromPassword(vector['project'],vector['uid'],vector['password']);
    final v=await c.decrypt(deviceKey(vector['id']),vector['cipher'],limit:4096);
    expect(v,vector['payload']);
    await expectLater(c.decrypt(vector['id'],vector['cipher'],limit:4096),throwsA(isA<FormatException>()));
  });
  test('registry heartbeat, rename, listing and monotonic revocation',()async{
    final c=await Cipher.fromPassword(vector['project'],vector['uid'],vector['password']);
    final f=FakeCloud(c),r=DeviceRegistry(f);
    final id=vector['id'] as String,other='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    await r.heartbeat(id,'Telefon',enrolled:false);expect(f.writes,1);
    await r.heartbeat(id,'Telefon',enrolled:true);expect(f.writes,1);
    await r.heartbeat(id,'Prywatny',enrolled:true);expect(f.writes,2);
    expect((await r.list()).single.name,'Prywatny');
    await expectLater(r.revoke(id,id),throwsA(isA<FormatException>()));
    await r.revoke(id,other);expect((await r.get(id))!.revoked,true);
    await expectLater(r.heartbeat(id,'Prywatny',enrolled:true),throwsA(isA<DeviceRevoked>()));
    await expectLater(r.heartbeat(other,'Brak',enrolled:true),throwsA(isA<DeviceRevoked>()));
    expect(f.writes,3);
  });
}
