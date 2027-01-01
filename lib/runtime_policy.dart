/// Device-local runtime preferences. No protocol or database schema changes.
const syncIntervals=<int>[15,30,60,120,300,900];
int normalizedSyncInterval(Object? value)=>value is int&&syncIntervals.contains(value)?value:30;
String intervalLabel(int seconds)=>seconds<60?'Co $seconds s':'Co ${seconds~/60} min';
const notificationKinds=<String>['event','reminder','task','payment','budget','work_shift','study','vehicle','travel'];
const widgetNames=<String,String>{
  'agenda':'Najbliższe terminy','tasks':'Zadania','shift':'Grafik pracy',
  'shopping':'Lista zakupów','budget':'Budżet','reminders':'Przypomnienia','today':'Podsumowanie dnia',
};
List<String> selection(Object? raw,Iterable<String> allowed){
  if(raw is! List)return allowed.toList();
  return allowed.where((key)=>raw.contains(key)).toList();
}
bool shouldPoll({required bool connected,required bool running,required bool automatic,required bool force,required bool localChange,required bool immediate,required DateTime now,required DateTime? lastAttempt,required DateTime? retryAfter,required int interval}){
  if(!connected||running)return false;
  if(force)return true;
  if(!automatic||retryAfter!=null&&now.isBefore(retryAfter))return false;
  if(localChange&&immediate)return true;
  return lastAttempt==null||now.difference(lastAttempt).isNegative||now.difference(lastAttempt).inSeconds>=interval;
}
/// Only a planned time inside the quiet interval moves to its end.
/// Stable across repeated reconciliation, independent of the current time.
DateTime quietDelivery(DateTime planned,{required bool enabled,required int start,required int end}){
  if(!enabled||start==end||start<0||start>=1440||end<0||end>=1440)return planned;
  final minute=planned.hour*60+planned.minute;
  final overnight=start>end;
  if(!overnight&&(minute<start||minute>=end))return planned;
  if(overnight&&minute<start&&minute>=end)return planned;
  final day=planned.day+(overnight&&minute>=start?1:0);
  return planned.isUtc?DateTime.utc(planned.year,planned.month,day,end~/60,end%60):DateTime(planned.year,planned.month,day,end~/60,end%60);
}
int validMinute(Object? value,int fallback)=>value is int&&value>=0&&value<1440?value:fallback;
String minuteLabel(int n)=>'${(n~/60).toString().padLeft(2,'0')}:${(n%60).toString().padLeft(2,'0')}';
