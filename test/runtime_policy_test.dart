import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/runtime_policy.dart';
import 'package:personal_assistant/recurrence.dart';
import 'package:personal_assistant/protocol.dart';

void main(){
  test('interval migration and local device selections',(){
    expect(normalizedSyncInterval(300),300);
    expect(normalizedSyncInterval('30'),30);
    expect(normalizedSyncInterval(17),30);
    expect(selection([],notificationKinds),isEmpty);
    expect(selection(['task','task','unknown'],notificationKinds),['task']);
    expect(selection(null,widgetNames.keys),contains('today'));
  });
  test('auto cycle respects offline mode, busy, interval, debounce and retry',(){
    final now=DateTime.utc(2027,1,1,12),prior=now.subtract(const Duration(seconds:10));
    bool run({bool connected=true,bool running=false,bool automatic=true,bool force=false,bool local=false,bool immediate=true,DateTime? retry,DateTime? last})=>shouldPoll(connected:connected,running:running,automatic:automatic,force:force,localChange:local,immediate:immediate,now:now,lastAttempt:last??prior,retryAfter:retry,interval:30);
    expect(run(),false);
    expect(run(local:true),true);
    expect(run(local:true,immediate:false),false);
    expect(run(local:true,retry:now.add(const Duration(seconds:60))),false);
    expect(run(automatic:false,local:true),false);
    expect(run(automatic:false,force:true),true);
    expect(run(connected:false,force:true),false);
    expect(run(running:true,force:true),false);
    expect(run(last:now.subtract(const Duration(seconds:30))),true);
    expect(run(last:now.add(const Duration(seconds:30))),true);
  });
  test('skip future payment scans but respect lead and invalid plans',(){
    final base={'title':'Rachunek','next':'2027-01-01 13:00','active':true,'repeat':'Co miesiąc','amount':10,'manual':true,'alert':true,'lead':30};
    final now=DateTime(2027,1,1,12,0);
    expect(planMayNeedWork(record('budget_plan',base),now),false);
    expect(planMayNeedWork(record('budget_plan',base),DateTime(2027,1,1,12,30)),true);
    expect(planMayNeedWork(record('budget_plan',{...base,'next':'invalid'}),now),true);
    expect(planMayNeedWork(record('budget_plan',{...base,'active':false}),now),false);
    expect(planMayNeedWork(record('budget_plan',{...base,'end':'2026-12-31'}),now),true);
    expect(planMayNeedWork(record('budget_plan',{...base,'manual':false}),DateTime(2027,1,1,12,30)),false);
  });
  test('quiet hours: overnight, ordinary, exact boundaries, and disabled',(){
    DateTime at(int hour,int minute)=>DateTime.utc(2027,1,1,hour,minute);
    DateTime q(DateTime date,{bool enabled=true,int start=1320,int end=360})=>quietDelivery(date,enabled:enabled,start:start,end:end);
    expect(q(at(21,59)),at(21,59));
    expect(q(at(22,0)),DateTime.utc(2027,1,2,6));
    expect(q(at(2,30)),at(6,0));
    expect(q(at(6,0)),at(6,0));
    expect(q(at(23,0),enabled:false),at(23,0));
    expect(q(at(12,30),start:720,end:780),at(13,0));
    expect(q(at(12,30),start:720,end:720),at(12,30));
  });
}
