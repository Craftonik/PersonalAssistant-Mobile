import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'model.dart';
import 'store.dart';
import 'protocol.dart';
import 'editor.dart';
import 'screens.dart';
import 'organizer_query.dart';

enum CalendarView { day,week,month }

class CalendarPage extends StatefulWidget {
  final Model model;
  final String kind;
  const CalendarPage({super.key,required this.model,required this.kind});
  @override State<CalendarPage> createState()=>_CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime selected;
  CalendarView view=CalendarView.month;
  String filter='all';
  Model get m=>widget.model;
  bool get shifts=>widget.kind=='work_shift';
  @override void initState(){super.initState();selected=calendarDay(DateTime.now());}
  DateTime stepped(int delta)=>switch(view){
    CalendarView.day=>calendarOffset(selected,delta),
    CalendarView.week=>calendarOffset(selected,7*delta),
    CalendarView.month=>monthOffset(selected,delta),
  };
  bool supported(DateTime day)=>day.year>=1900&&day.year<=2200;
  void select(DateTime date){if(supported(date))setState(()=>selected=calendarDay(date));}
  List<Entry> onDay(List<Entry> rows,DateTime day)=>rows.where((e)=>occursOnDay(e.kind,e.data,day)).toList()
    ..sort((a,b)=>(entryDate(a.data)??day).compareTo(entryDate(b.data)??day));
  Future<void> jump(BuildContext c) async{
    final day=await showDatePicker(context:c,initialDate:selected,firstDate:DateTime(1900),lastDate:DateTime(2200,12,31));
    if(day!=null&&mounted)select(day);
  }
  String format(DateTime day,String mask)=>DateFormat(mask,'pl_PL').format(day);
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_){
    final month=DateTime(selected.year,selected.month),week=weekStart(selected);
    final rows=m.visible.where((e)=>shifts?e.kind=='work_shift':filter=='all'||!m.enabled.contains(filter)||e.kind==filter).toList();
    final selectedRows=onDay(rows,selected);
    final title=switch(view){
      CalendarView.day=>format(selected,'d MMMM yyyy'),
      CalendarView.week=>'${format(week,'dd.MM.yyyy')} – ${format(calendarOffset(week,6),'dd.MM.yyyy')}',
      CalendarView.month=>format(month,'LLLL yyyy'),
    };
    final minutes=shifts?rows.where((e)=>e.data['work_day'].toString().startsWith(dayStamp(month).substring(0,7))).fold<int>(0,(n,e)=>n+(e.data['minutes'] as int? ?? 0)):0;
    final scheme=Theme.of(c).colorScheme;
    return Scaffold(
      appBar:AppBar(title:Text(module(widget.kind).title),actions:[
        IconButton(tooltip:'Wybierz datę',onPressed:()=>jump(c),icon:const Icon(Icons.calendar_today)),
        IconButton(tooltip:'Ulubiony moduł',icon:Icon(m.favorites.contains(widget.kind)?Icons.star_rounded:Icons.star_border,color:m.favorites.contains(widget.kind)?Colors.amber:null),onPressed:() async{
          final fav=List<String>.from(m.favorites);
          if(fav.contains(widget.kind)){fav.remove(widget.kind);}else{fav.add(widget.kind);}
          await m.change('favorites',fav);
        }),
      ]),
      floatingActionButton:FloatingActionButton(tooltip:'Dodaj wpis',onPressed:()=>showEditor(c,m,widget.kind,day:selected),child:const Icon(Icons.add)),
      body:ListView(padding:const EdgeInsets.fromLTRB(14,6,14,92),children:[
        Wrap(spacing:8,runSpacing:4,alignment:WrapAlignment.center,children:[
          for(final v in CalendarView.values)ChoiceChip(label:Text(switch(v){CalendarView.day=>'Dzień',CalendarView.week=>'Tydzień',CalendarView.month=>'Miesiąc'}),selected:view==v,onSelected:(_)=>setState(()=>view=v)),
          ActionChip(avatar:const Icon(Icons.today,size:17),label:const Text('Dzisiaj'),onPressed:()=>select(DateTime.now())),
        ]),
        Row(children:[
          IconButton(tooltip:'Poprzedni okres',onPressed:supported(stepped(-1))?()=>select(stepped(-1)):null,icon:const Icon(Icons.chevron_left)),
          Expanded(child:Text(title,textAlign:TextAlign.center,style:Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w700))),
          IconButton(tooltip:'Następny okres',onPressed:supported(stepped(1))?()=>select(stepped(1)):null,icon:const Icon(Icons.chevron_right)),
        ]),
        if(!shifts)Padding(padding:const EdgeInsets.only(bottom:10),child:DropdownButtonFormField<String>(
          value:m.enabled.contains(filter)?filter:'all',isExpanded:true,
          decoration:const InputDecoration(labelText:'Pokaż wpisy'),
          items:[const DropdownMenuItem(value:'all',child:Text('Wszystkie aktywne moduły')),
            for(final mod in modules.where((mod)=>m.enabled.contains(mod.kind)&&(fields[mod.kind]?.any((f)=>['date','work_day','journal_date','next'].contains(f.key))??false)))
              DropdownMenuItem(value:mod.kind,child:Text(mod.title))],
          onChanged:(v)=>setState(()=>filter=v??'all'),
        )),
        if(shifts)Card(child:ListTile(leading:const Icon(Icons.access_time),title:Text('${minutes~/60} h ${minutes%60} min'),subtitle:Text('Czas pracy: ${format(month,'LLLL yyyy')} (wg dnia rozpoczęcia)'))),
        if(view==CalendarView.month)...[
          monthGrid(c,month,rows),
          const SizedBox(height:12),
        ],
        if(view==CalendarView.week)
          for(var i=0;i<7;i++)...[
            if(supported(calendarOffset(week,i)))dayCard(c,calendarOffset(week,i),onDay(rows,calendarOffset(week,i))),
          ]
        else ...[
          Text(format(selected,'EEEE, d MMMM'),style:Theme.of(c).textTheme.titleLarge),
          const SizedBox(height:8),
          if(selectedRows.isEmpty)Card(child:Padding(padding:const EdgeInsets.all(20),child:Text('Brak wpisów w tym dniu.',style:TextStyle(color:scheme.onSurfaceVariant)))),
          for(final e in selectedRows)EntryTile(model:m,entry:e),
        ],
      ]),
    );
  });
  Widget dayCard(BuildContext c,DateTime day,List<Entry> entries){
    final chosen=dayStamp(day)==dayStamp(selected);
    final scheme=Theme.of(c).colorScheme;
    return Card(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ListTile(
        selected:chosen,selectedColor:scheme.primary,
        title:Text(format(day,'EEEE, d MMMM'),style:const TextStyle(fontWeight:FontWeight.w600)),
        subtitle:Text(entries.isEmpty?'Brak wpisów':'Liczba wpisów: ${entries.length}'),
        onTap:()=>select(day),
        trailing:IconButton(tooltip:'Dodaj w tym dniu',icon:const Icon(Icons.add_circle_outline),onPressed:(){select(day);showEditor(c,m,widget.kind,day:day);}),
      ),
      for(final e in entries)EntryTile(model:m,entry:e,compact:true),
    ]));
  }
  Widget monthGrid(BuildContext c,DateTime month,List<Entry> rows){
    final length=DateTime(month.year,month.month+1,0).day,offset=month.weekday-1;
    final scheme=Theme.of(c).colorScheme,today=dayStamp(DateTime.now());
    return Card(child:Padding(padding:const EdgeInsets.all(9),child:Column(children:[
      Row(children:[for(final name in ['Pon','Wt','Śr','Czw','Pt','Sob','Nd'])Expanded(child:Text(name,textAlign:TextAlign.center,style:const TextStyle(fontSize:11,fontWeight:FontWeight.w600)))]),
      const SizedBox(height:7),
      GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:((length+offset+6)~/7)*7,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:7,childAspectRatio:0.91),itemBuilder:(c,i){
        final n=i-offset+1;if(n<1||n>length)return const SizedBox();
        final date=DateTime(month.year,month.month,n),stamp=dayStamp(date),chosen=stamp==dayStamp(selected),isToday=stamp==today;
        final matches=onDay(rows,date);
        return Semantics(label:'${format(date,'d MMMM')}, liczba wpisów: ${matches.length}',selected:chosen,button:true,child:InkWell(
          borderRadius:BorderRadius.circular(12),onTap:()=>select(date),onLongPress:()=>showEditor(c,m,widget.kind,day:date),
          child:Container(margin:const EdgeInsets.all(2),decoration:BoxDecoration(
            color:chosen?scheme.primary:null,borderRadius:BorderRadius.circular(12),
            border:isToday?Border.all(color:scheme.primary,width:1.5):null),
            child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
              Text('$n',style:TextStyle(color:chosen?scheme.onPrimary:null,fontWeight:chosen||isToday?FontWeight.bold:null)),
              if(matches.isNotEmpty)Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                for(final e in matches.take(3))Container(margin:const EdgeInsets.all(1),width:5,height:5,decoration:BoxDecoration(color:chosen?scheme.onPrimary:module(e.kind).color,shape:BoxShape.circle)),
              ]),
            ]),
          ),
        ));
      })
    ])));
  }
}
