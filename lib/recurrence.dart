import 'protocol.dart';

// Desktop uses naive wall-clock dates. Treat these as UTC only for arithmetic,
// not as actual UTC instants (no daylight-saving shift when adding a month/day).
const paymentRepeats=['Codziennie','Co tydzień','Co miesiąc','Co rok'];
DateTime wallClock(DateTime value)=>DateTime.utc(value.year,value.month,value.day,value.hour,value.minute,value.second,value.millisecond,value.microsecond);
DateTime? parseWall(dynamic input){
  if(input is! String || !RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$').hasMatch(input))return null;
  final d=DateTime.tryParse('${input.replaceFirst(' ','T')}:00Z');
  return d!=null&&stamp(d)==input?d:null;
}
DateTime? parseWallDay(dynamic input) {
  if(input is! String||input.isEmpty)return null;
  return parseWall('$input 00:00');
}
DateTime nextWall(DateTime current,String repeat,int anchor){
  if(repeat=='Codziennie'||repeat=='Co tydzień')return current.add(Duration(days:repeat=='Codziennie'?1:7));
  if(!paymentRepeats.contains(repeat)||anchor<1||anchor>31)throw const FormatException('Nieprawidłowy cykl.');
  final start=DateTime.utc(current.year,current.month+(repeat=='Co rok'?12:1),1);
  final last=DateTime.utc(start.year,start.month+1,0).day;
  return DateTime.utc(start.year,start.month,anchor.clamp(1,last).toInt(),current.hour,current.minute);
}

/// Cheap predicate for the foreground scheduler. Invalid active rules still go
/// through the full generator so they are reported rather than silently skipped.
bool planMayNeedWork(Json plan,DateTime localNow){
  if(plan['kind']!='budget_plan'||plan['deleted']==true)return false;
  final d=plan['data'];
  if(d is! Map||d['active']!=true)return false;
  final start=parseWall(d['next']),repeat=d['repeat'],endValue=d['end']??'',end=parseWallDay(endValue);
  final amount=d['amount'],rawLead=d['lead']??0,anchor=d['anchor'] is int?d['anchor'] as int:start?.day;
  if(start==null||repeat is! String||!paymentRepeats.contains(repeat)||anchor==null||anchor<1||anchor>31||
      (endValue!=''&&end==null)||amount is! num||!amount.isFinite||amount<0||rawLead is! int||rawLead<0||rawLead>525600||d['title'] is! String)return true;
  if(end!=null&&parseWallDay(dayStamp(start))!.isAfter(end))return true;
  final lead=d['manual']!=false&&d['alert']==true?rawLead:0;
  return !start.subtract(Duration(minutes:lead)).isAfter(wallClock(localNow));
}

/// Exact IDs of generated payments match sync_engine.read_local on Windows.
String occurrenceId(String planId,String when)=>derived(['payment',planId,when]);
class Generation {
  final Map<String,Json> writes;
  final int created,processed,invalid;
  const Generation(this.writes,this.created,this.processed,this.invalid);
}
Generation generatePayments(Map<String,Json> records,DateTime localNow,{Set<String> blocked=const {},int limit=1000}) {
  final writes=<String,Json>{};
  var created=0,processed=0,invalid=0;
  final now=wallClock(localNow);
  for(final entry in records.entries){
    final id=entry.key,plan=entry.value;
    if(plan['kind']!='budget_plan'||plan['deleted']==true||blocked.contains(id))continue;
    if(processed>=limit)break;
    final d=Map<String,dynamic>.from(plan['data'] as Map);
    if(d['active']!=true)continue;
    final start=parseWall(d['next']),repeat=d['repeat'];
    final amount=d['amount'],rawAnchor=d['anchor'],rawLead=d['lead']??0;
    final anchor=rawAnchor is int?rawAnchor:start?.day;
    final endValue=d['end']??'',end=parseWallDay(endValue);
    if(start==null||repeat is! String||!paymentRepeats.contains(repeat)||anchor==null||anchor<1||anchor>31||
        (endValue!=''&&end==null)||amount is! num||!amount.isFinite||amount<0||rawLead is! int||
        rawLead<0||rawLead>525600||d['title'] is! String){
      invalid++;continue;
    }
    final manual=d['manual']!=false;
    final alert=manual&&d['alert']==true;
    final lead=alert?rawLead:0;
    DateTime dt=start;
    var changed=false;
    while(processed<limit){
      if(end!=null&&parseWallDay(dayStamp(dt))!.isAfter(end)){d['active']=false;changed=true;break;}
      if(dt.subtract(Duration(minutes:lead)).isAfter(now))break;
      final when=stamp(dt),key=occurrenceId(id,when);
      // A purged or paid occurrence still counts as generated. Never resurrect it.
      // Conflicted occurrence: stop advancing this plan until the decision arrives.
      if(blocked.contains(key))break;
      if(!records.containsKey(key)&&!writes.containsKey(key)){
        final payment=record('payment',{
          'title':d['title'],'body':d['body']??'','amount':amount,
          'category':d['category']??'Rachunek','flow':'Wydatek','date':when,
          'status':manual?'Do zapłaty':'Opłacone','manual':manual,
          'alert':alert,'lead':lead,'repeat':'Nie','occurrence':when,
          'auto_booked':!manual,
        },links:{'plan_id':id});
        writes[key]=payment;created++;
      }
      dt=nextWall(dt,repeat,anchor);
      d['next']=stamp(dt);changed=true;processed++;
    }
    if(end!=null&&parseWallDay(dayStamp(dt))!.isAfter(end)&&d['active']==true){d['active']=false;changed=true;}
    if(changed)writes[id]={...plan,'data':d};
  }
  return Generation(writes,created,processed,invalid);
}
