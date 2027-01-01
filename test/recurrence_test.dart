import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/protocol.dart';
import 'package:personal_assistant/recurrence.dart';

Map<String,Json> records(dynamic data)=>(data as Map).map((k,v)=>MapEntry(k as String,Map<String,dynamic>.from(v as Map)));

void main(){
  test('Generator zbieżny z Python/Windows: 5 płatności, 2 reguły',(){
    final fixture=jsonDecode(File('test/desktop_recurring.json').readAsStringSync());
    final input=records(fixture['before']),expected=records(fixture['writes']);
    final now=parseWall(fixture['at'])!;
    final result=generatePayments(input,now);
    expect(result.created,fixture['created']);
    expect(result.invalid,0);
    expect(result.writes,expected);
    for(final e in result.writes.entries){
      validateRecord(e.key,e.value);
      expect(digest(e.value),digest(expected[e.key]));
    }
    final second=generatePayments({...input,...result.writes},now);
    expect(second.created,0);
    expect(second.writes,isEmpty);
  });
  const planId='1234567890abcdef1234567890abcdef';
  final plan=record('budget_plan',{'title':'Opłata','amount':10.0,'next':'2027-01-31 10:00','repeat':'Co miesiąc','anchor':31,'end':'','active':true,'manual':true,'alert':false,'lead':0});
  final now=DateTime(2027,2,28,12);
  test('Miesiąc bez 31 dni, powrót do 31, rok przestępny',(){
    final a=parseWall('2027-01-31 10:00')!;
    final b=nextWall(a,'Co miesiąc',31);
    expect(stamp(b),'2027-02-28 10:00');
    expect(stamp(nextWall(b,'Co miesiąc',31)),'2027-03-31 10:00');
    expect(stamp(nextWall(parseWall('2027-02-28 10:00')!,'Co rok',29)),'2028-02-29 10:00');
    expect(parseWall('2027-02-29 10:00'),isNull);
  });
  test('Istniejąca zapłacona pozycja ani znacznik usunięcia nie zostają nadpisane',(){
    final a=occurrenceId(planId,'2027-01-31 10:00'),b=occurrenceId(planId,'2027-02-28 10:00');
    final generated=generatePayments({planId:plan},now);
    final paid=Map<String,dynamic>.from(generated.writes[a]!);
    paid['data']={...(paid['data'] as Map),'status':'Opłacone'};
    final result=generatePayments({planId:plan,a:paid,b:purged},now);
    expect(result.created,0);
    expect(result.writes.keys,[planId]);
    expect(result.writes[planId]!['data']['next'],'2027-03-31 10:00');
  });
  test('Konflikt reguły lub pozycji zatrzymuje jej generator',(){
    final a=occurrenceId(planId,'2027-01-31 10:00');
    expect(generatePayments({planId:plan},now,blocked:{planId}).writes,isEmpty);
    expect(generatePayments({planId:plan},now,blocked:{a}).writes,isEmpty);
  });
  test('Limit partii pozwala kontynuować później i nie tworzy duplikatów',(){
    final first=generatePayments({planId:plan},now,limit:1);
    expect(first.created,1);
    expect(first.writes[planId]!['data']['next'],'2027-02-28 10:00');
    final next=generatePayments({planId:plan,...first.writes},now,limit:1);
    expect(next.created,1);
    expect(next.writes.containsKey(occurrenceId(planId,'2027-01-31 10:00')),false);
  });
}
