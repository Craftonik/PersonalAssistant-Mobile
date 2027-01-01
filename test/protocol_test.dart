import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/protocol.dart';

void main(){
  test('Kodowanie, suma kontrolna i AES-GCM zgodne z Windows 0.10',() async{
    final v=jsonDecode(File('test/desktop_vector.json').readAsStringSync()) as Map;
    final value=Map<String,dynamic>.from(v['value'] as Map);
    expect(canonical(value),v['canonical']);
    expect(digest(value),v['digest']);
    final cipher=await Cipher.fromPassword(v['project'] as String,v['uid'] as String,v['password'] as String);
    expect(await cipher.decrypt(v['key'] as String,v['cipher'] as String),value);
    expect(await cipher.encrypt(v['key'] as String,value,nonce:List<int>.from(v['nonce'] as List)),v['cipher']);
    expect(derived(['work_shift','2027-01-03']),v['shift_id']);
    await expectLater(cipher.decrypt('00000000000000000000000000000000',v['cipher'] as String),throwsFormatException);
  },timeout:const Timeout(Duration(minutes:3)));
  test('Trzystronne rozpoznawanie zmian i konfliktów',(){
    final a=record('note',{'title':'A'}),b=record('note',{'title':'B'}),c=record('note',{'title':'C'});
    expect(modeFor(a,a,digest(a)),'same');
    expect(modeFor(b,a,digest(a)),'push');
    expect(modeFor(a,b,digest(a)),'pull');
    expect(modeFor(b,c,digest(a)),'conflict');
    expect(modeFor(b,c,digest(a),choice:'cloud',localHash:digest(b),cloudHash:digest(c)),'pull');
    expect(modeFor(b,a,digest(a),choice:'cloud',localHash:digest(b),cloudHash:digest(c)),'push');
    expect(modeFor(null,a,''),'pull');
    expect(modeFor(a,null,''),'push');
    expect(modeFor(purged,a,digest(a)),'push');
  });
  test('Grafik: nocna zmiana i walidacja tożsamości',(){
    final id=derived(['work_shift','2027-01-03']);
    final data=shiftData('2027-01-03','Praca','22:00','06:00',true,30,'');
    expect(data['minutes'],480);expect(data['end'],'2027-01-04 06:00');
    validateRecord(id,record('work_shift',data));
    expect(()=>validateRecord('0123456789abcdef0123456789abcdef',record('work_shift',data)),throwsFormatException);
  });
  test('Chronione rodzaje wpisów i ścieżki lokalne',(){
    expect(included(record('note',{'title':'Fotografia','body_html':'<img src=x>'})),false);
    expect(included(record('favorite',{'title':'Plik','target':'C:/plik.txt'})),false);
    expect(included(record('favorite',{'title':'WWW','target':'https://example.com'})),true);
  });
}
