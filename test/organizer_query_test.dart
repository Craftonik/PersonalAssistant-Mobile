import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/organizer_query.dart';
import 'package:personal_assistant/protocol.dart';

void main(){
  test('day and week navigation crosses month and year boundaries',(){
    expect(dayStamp(weekStart(DateTime(2027,1,1))),'2026-12-28');
    expect(dayStamp(calendarOffset(DateTime(2026,12,31),1)),'2027-01-01');
    expect(dayStamp(monthOffset(DateTime(2027,1,31),1)),'2027-02-28');
    expect(dayStamp(monthOffset(DateTime(2028,1,31),1)),'2028-02-29');
  });
  test('calendar finds multiday events and overnight work without counting midnight end',(){
    final overnight=shiftData('2027-01-01','Praca','22:00','06:00',false,0,'');
    expect(occursOnDay('work_shift',overnight,DateTime(2027,1,1)),true);
    expect(occursOnDay('work_shift',overnight,DateTime(2027,1,2)),true);
    expect(occursOnDay('work_shift',overnight,DateTime(2027,1,3)),false);
    expect(overnight['minutes'],480);
    final event={'date':'2027-01-01 10:00','end':'2027-01-03 00:00'};
    expect(occursOnDay('event',event,DateTime(2027,1,2)),true);
    expect(occursOnDay('event',event,DateTime(2027,1,3)),false);
    expect(occursOnDay('task',event,DateTime(2027,1,2)),false);
  });
  test('search supports Polish letters, terms in different fields and local OCR',(){
    final data={'title':'Łódź – spotkanie','body':'Zażółć gęślą jaźń','category':'Praca'};
    expect(organizerMatches(data,'lodz praca'),true);
    expect(organizerMatches(data,'zazolc gesla jazn'),true);
    expect(organizerMatches(data,'lodz brak'),false);
    expect(organizerMatches({'title':'Paragon','text':'Żółty ser'},'zolty ser'),true);
    expect(organizerMatches({'body_html':'<img src="internal-secret">'},'internal-secret'),false);
    expect(organizerMatches({'amount':12345},'12345',privacy:true),false);
    expect(organizerMatches({'amount':12345},'12345'),true);
  });
  test('date filters use local days and tolerate malformed dates',(){
    final today=DateTime(2027,1,2,18);
    expect(entryDate({'journal_date':'2027-01-02'}),DateTime(2027,1,2));
    expect(entryDate({'date':'2027-02-30'}),isNull);
    expect(matchesDateFilter(DateTime(2027,1,2,1),DateFilter.today,today),true);
    expect(matchesDateFilter(DateTime(2027,1,8,23,59),DateFilter.nextSeven,today),true);
    expect(matchesDateFilter(DateTime(2027,1,9),DateFilter.nextSeven,today),false);
    expect(matchesDateFilter(null,DateFilter.noDate,today),true);
  });
}
