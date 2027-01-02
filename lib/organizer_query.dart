import 'protocol.dart';

// Local presentation only: none of these helpers change records or sync state.
DateTime calendarDay(DateTime d) => DateTime(d.year,d.month,d.day);
DateTime calendarOffset(DateTime d,int days) => DateTime(d.year,d.month,d.day+days);
DateTime weekStart(DateTime d) => calendarOffset(calendarDay(d),1-d.weekday);
DateTime monthOffset(DateTime d,int months) {
  final m=DateTime(d.year,d.month+months);
  final last=DateTime(m.year,m.month+1,0).day;
  return DateTime(m.year,m.month,d.day.clamp(1,last).toInt());
}

DateTime? organizerDate(dynamic value) {
  final timed=parseDate(value);
  if(timed!=null)return timed;
  if(value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value))return null;
  final d=DateTime.tryParse(value);
  return d!=null&&dayStamp(d)==value?d:null;
}

DateTime? entryDate(Json data) {
  for(final field in ['date','work_day','journal_date','next']){
    final d=organizerDate(data[field]);
    if(d!=null)return d;
  }
  return null;
}

bool occursOnDay(String kind,Json data,DateTime day) {
  final start=entryDate(data);
  if(start==null)return false;
  final a=calendarDay(day),b=calendarOffset(a,1);
  if(!start.isBefore(b))return false;
  if(!start.isBefore(a))return true;
  if(!['event','travel','work_shift'].contains(kind))return false;
  final end=organizerDate(data['end']);
  // A range ending at midnight does not occupy the following day.
  return end!=null&&end.isAfter(start)&&end.isAfter(a);
}

String normalizeSearch(String value) {
  const accented='ąćęłńóśźż', plain='acelnoszz';
  var s=value.toLowerCase();
  for(var i=0;i<accented.length;i++){s=s.replaceAll(accented[i],plain[i]);}
  return s.replaceAll(RegExp(r'[\u0300-\u036f]'),'');
}

const _nonSearchFields={'body_html','notified','snooze','history','lead','alert','password','token','path'};
const _privateFields={'amount','amount_cents','unit_price','target_cents','goal_amount'};
bool organizerMatches(Json data,String query,{bool privacy=false}) {
  final terms=normalizeSearch(query).trim().split(RegExp(r'\s+')).where((s)=>s.isNotEmpty).toList();
  if(terms.isEmpty)return true;
  final values=<String>[];
  void visit(Object? value,int depth) {
    if(depth>5)return;
    if(value is String||value is num){values.add(value.toString());}
    else if(value is List){for(final child in value){visit(child,depth+1);}}
    else if(value is Map){for(final e in value.entries){
      if(_nonSearchFields.contains(e.key)||(privacy&&_privateFields.contains(e.key)))continue;
      visit(e.value,depth+1);
    }}
  }
  visit(data,0);
  final haystack=normalizeSearch(values.join(' '));
  return terms.every(haystack.contains);
}

enum DateFilter { any,today,nextSeven,noDate }
bool matchesDateFilter(DateTime? date,DateFilter filter,DateTime now) {
  if(filter==DateFilter.any)return true;
  if(filter==DateFilter.noDate)return date==null;
  if(date==null)return false;
  final day=calendarDay(now);
  final end=calendarOffset(day,filter==DateFilter.today?1:7);
  return !date.isBefore(day)&&date.isBefore(end);
}

const completedStatuses={'Gotowe','Opłacone','Zatwierdzona'};
const openStatuses={'Do zrobienia','W trakcie','Do kupienia','Do zapłaty','Do zatwierdzenia','Planowane'};
