import 'package:flutter/material.dart';
import 'protocol.dart';
import 'store.dart';
import 'model.dart';
import 'recurrence.dart';

class Field {
  final String key,label,type;
  final List<String> options;
  final bool required;
  const Field(this.key,this.label,[this.type='text',this.options=const [],this.required=false]);
}
const repeat=['Nie','Codziennie','Co tydzień','Co miesiąc','Co rok'];
const alert=Field('alert','Przypomnienie','bool');
const lead=Field('lead','Wyprzedzenie (min)','int');
const duration=Field('date','Termin','date');
const optionalDate=Field('date','Termin (opcjonalny)','optionalDate');
const body=Field('body','Notatka','memo');
const fields=<String,List<Field>>{
 'event':[Field('date','Początek','date'),Field('end','Koniec','date'),Field('category','Kategoria','choice',['Prywatne','Spotkania','Płatności','Zdrowie','Inne']),Field('place','Miejsce'),alert,lead,Field('repeat','Powtarzanie','choice',repeat),body],
 'reminder':[duration,alert,lead,Field('repeat','Powtarzanie','choice',repeat),body],
 'task':[optionalDate,Field('priority','Priorytet','choice',['Normalny','Wysoki','Niski']),Field('status','Status','choice',['Do zrobienia','W trakcie','Gotowe']),alert,lead,Field('checklist','Podzadania (po jednym wierszu)','memo'),body],
 'note':[Field('category','Folder'),Field('pinned','Przypięta','bool'),body],
 'journal':[Field('journal_date','Data dziennika','day'),body],
 'shopping':[Field('category','Nazwa listy'),Field('quantity','Ilość (np. 2 szt.)'),Field('unit_price','Cena jednostkowa (opcjonalna)','optionalMoney'),Field('status','Status','choice',['Do kupienia','Gotowe']),body],
 'payment':[duration,Field('amount','Kwota (PLN)','money'),Field('category','Rodzaj','choice',['Rachunek','Subskrypcja','Rata','Inne']),Field('status','Status','choice',['Do zapłaty','Opłacone']),alert,lead,body],
 'budget':[duration,Field('flow','Rodzaj','choice',['Wydatek','Przychód']),Field('amount','Kwota (PLN)','money'),Field('category','Kategoria'),Field('status','Status','choice',['Opłacone','Zatwierdzona','Do zapłaty','Do zatwierdzenia']),alert,lead,body],
 'budget_plan':[Field('next','Pierwszy / następny termin','date'),Field('amount','Kwota (PLN)','money'),Field('category','Rodzaj','choice',['Subskrypcja','Rachunek','Rata','Inne']),Field('repeat','Powtarzanie','choice',paymentRepeats),Field('end','Naliczaj do (puste = bezterminowo)','optionalDay'),Field('manual','Potwierdzam każdą opłatę ręcznie','bool'),alert,lead,body],
 'budget_goal':[Field('goal_amount','Cel (PLN)','money'),body],
 'favorite':[Field('target','Adres https:// lub http://','url'),Field('category','Grupa'),body],
 'contact':[Field('phone','Telefon'),Field('email','E-mail'),Field('birthday','Urodziny (RRRR-MM-DD)'),Field('address','Adres'),body],
 'study':[Field('category','Rodzaj','choice',['Zajęcia','Egzamin','Zaliczenie','Projekt','Materiał','Inne']),Field('subject','Przedmiot / kierunek'),Field('place','Sala / miejsce'),Field('target','Link'),optionalDate,Field('status','Status','choice',['Planowane','W trakcie','Gotowe']),alert,lead,Field('repeat','Powtarzanie','choice',repeat),body],
 'vehicle':[Field('category','Rodzaj','choice',['Pojazd','Ubezpieczenie','Przegląd','Serwis','Naprawa','Tankowanie','Inny koszt']),Field('vehicle_name','Pojazd / model'),Field('registration','Numer rejestracyjny'),Field('mileage','Przebieg (km)'),Field('amount','Koszt (opcjonalny)','optionalMoney'),optionalDate,Field('status','Status','choice',['Planowane','W trakcie','Gotowe']),alert,lead,body],
 'travel':[Field('category','Rodzaj','choice',['Wyjazd','Rezerwacja','Transport','Nocleg','Atrakcja','Do spakowania','Inne']),Field('destination','Kierunek'),Field('place','Adres / miejsce'),Field('target','Link'),optionalDate,Field('end','Powrót (opcjonalny)','optionalDate'),Field('amount','Koszt (opcjonalny)','optionalMoney'),Field('checklist','Plan / lista rzeczy','memo'),Field('status','Status','choice',['Planowane','W trakcie','Gotowe']),alert,lead,body],
 'work_shift':[Field('work_day','Dzień','day'),Field('shift_type','Rodzaj','choice',['Praca','Wolne','Urlop','L4']),Field('start','Od (HH:mm)'),Field('finish','Do (HH:mm)'),alert,lead,body],
};
Future<void> showEditor(BuildContext context,Model model,String kind,{Entry? entry,DateTime? day}) async{
  await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>Editor(model:model,kind:kind,entry:entry,day:day)));
}
class Editor extends StatefulWidget {
  final Model model;final String kind;final Entry? entry;final DateTime? day;
  const Editor({super.key,required this.model,required this.kind,this.entry,this.day});
  @override State<Editor> createState()=>_EditorState();
}
class _EditorState extends State<Editor>{
  late Json data;
  final controllers=<String,TextEditingController>{};
  bool busy=false;
  String? error;
  String get k=>widget.kind;
  Model get m=>widget.model;
  List<Field> get fs=>[if(k!='work_shift')const Field('title','Nazwa'),...(fields[k]??[])];
  @override void initState(){
    super.initState();data=widget.entry?.data??{};
    final now=widget.day??DateTime.now();
    if(k=='budget_plan'){
      data['manual']??=true;data['alert']??=true;data['repeat']??='Co miesiąc';
      data['active']??=true;
    }
    for(final f in fs){
      if(f.key=='goal_amount')data[f.key]=((data['target_cents'] as num? ?? 0)/100).toStringAsFixed(2);
      if(f.type=='bool'){data[f.key]??=['event','reminder','payment'].contains(k)&&f.key=='alert';continue;}
      if(f.type=='choice'){data[f.key]??=f.options.first;continue;}
      if(f.type=='date')data[f.key]??=stamp(f.key=='end'?now.add(const Duration(hours:1)):now);
      if(f.type=='day')data[f.key]??=dayStamp(now);
      final v=data[f.key]??(f.key=='start'?'06:00':f.key=='finish'?'14:00':f.type=='int'?'0':'');
      controllers[f.key]=TextEditingController(text:v.toString());
    }
  }
  @override void dispose(){for(final c in controllers.values){c.dispose();}super.dispose();}
  Future<void> selectDate(Field f) async{
    final c=controllers[f.key]!;
    final initial=DateTime.tryParse(c.text)??DateTime.now();
    final selected=await showDatePicker(context:context,initialDate:initial,firstDate:DateTime(1900),lastDate:DateTime(2200,12,31));
    if(selected==null||!mounted)return;
    if(f.type=='day'||f.type=='optionalDay'){setState(()=>c.text=dayStamp(selected));return;}
    final time=await showTimePicker(context:context,initialTime:TimeOfDay.fromDateTime(initial));
    if(time==null||!mounted)return;
    setState(()=>c.text=stamp(DateTime(selected.year,selected.month,selected.day,time.hour,time.minute)));
  }
  Widget input(Field f){
    if(k=='work_shift'&&data['shift_type']!='Praca'&&['start','finish','lead','alert'].contains(f.key))return const SizedBox.shrink();
    if(k=='budget_plan'){
      if(f.key=='next'&&widget.entry!=null)return TextField(controller:controllers[f.key],readOnly:true,enabled:false,decoration:InputDecoration(labelText:f.label,helperText:'Istniejący termin zachowany'));
      if((f.key=='alert'&&data['manual']!=true)||(f.key=='lead'&&(data['manual']!=true||data['alert']!=true)))return const SizedBox.shrink();
    }
    if(f.type=='bool')return SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(f.label),value:data[f.key]==true,onChanged:(v)=>setState(()=>data[f.key]=v));
    if(f.type=='choice'){
      final current=data[f.key].toString(),opts={...f.options,current};
      return DropdownButtonFormField<String>(value:current,decoration:InputDecoration(labelText:f.label),isExpanded:true,items:opts.map((v)=>DropdownMenuItem(value:v,child:Text(v,overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setState(()=>data[f.key]=v));
    }
    final c=controllers[f.key]!;
    final date=['date','optionalDate','day','optionalDay'].contains(f.type);
    return TextField(controller:c,readOnly:date,onTap:date?()=>selectDate(f):null,
      maxLines:f.type=='memo'?5:1,textCapitalization:f.type=='memo'||f.key=='title'?TextCapitalization.sentences:TextCapitalization.none,
      keyboardType:['money','optionalMoney','int'].contains(f.type)?const TextInputType.numberWithOptions(decimal:true):f.type=='url'?TextInputType.url:null,
      decoration:InputDecoration(labelText:f.label,suffixIcon:date?Row(mainAxisSize:MainAxisSize.min,children:[if(f.type=='optionalDate'||f.type=='optionalDay')IconButton(tooltip:'Wyczyść',onPressed:()=>setState(c.clear),icon:const Icon(Icons.clear)),const Padding(padding:EdgeInsets.only(right:12),child:Icon(Icons.calendar_today))]):null));
  }
  Future<void> save() async{
    if(busy)return;
    setState((){busy=true;error=null;});
    try{
      final d={...data};
      for(final f in fs){
        if(!controllers.containsKey(f.key))continue;
        final v=controllers[f.key]!.text.trim();
        if(['money','optionalMoney'].contains(f.type)){
          if(v.isEmpty&&f.type=='optionalMoney'){d[f.key]=null;continue;}
          final n=double.tryParse(v.replaceAll(',','.'));
          if(n==null||!n.isFinite||n<0||n>100000000)throw FormatException('Podaj poprawną kwotę: ${f.label}.');
          d[f.key]=(n*100).round()/100;
        }else if(f.type=='int'){
          final n=int.tryParse(v);if(n==null||n<0||n>525600)throw FormatException('Niepoprawna liczba: ${f.label}.');d[f.key]=n;
        }else{d[f.key]=v;}
      }
      if(k!='work_shift'&&(d['title'] as String? ?? '').isEmpty)throw const FormatException('Wpisz nazwę.');
      if(d['alert']==true&&k!='work_shift'&&k!='budget_plan'&&parseDate(d['date'])==null)throw const FormatException('Wybierz termin przypomnienia.');
      if(parseDate(d['end'])!=null&&parseDate(d['date'])!=null&&parseDate(d['end'])!.isBefore(parseDate(d['date'])!))throw const FormatException('Koniec nie może poprzedzać początku.');
      if(k=='favorite'&&!(d['target'].toString().startsWith('https://')||d['target'].toString().startsWith('http://')))throw const FormatException('Podaj adres strony http:// lub https://.');
      if(k=='budget_goal'){final cents=((d.remove('goal_amount') as num)*100).round();if(cents<=0)throw const FormatException('Cel musi być większy od zera.');d['target_cents']=cents;d['history']??=[];}
      if(k=='budget_plan'){
        final next=parseWall(d['next']);
        final end=parseWallDay(d['end']);
        if(next==null||!paymentRepeats.contains(d['repeat'])||(d['end']!=''&&end==null)||end!=null&&end.isBefore(DateTime.utc(next.year,next.month,next.day)))throw const FormatException('Podaj poprawny termin oraz okres.');
        if((d['amount'] as num)<=0)throw const FormatException('Kwota musi być dodatnia.');
        if((d['lead'] as int)>43200)throw const FormatException('Wyprzedzenie najwyżej 30 dni.');
        final priorAnchor=widget.entry?.data['anchor'];
        d['anchor']=d['repeat']==widget.entry?.data['repeat']&&priorAnchor is int&&priorAnchor>=1&&priorAnchor<=31?priorAnchor:next.day;
        d['manual']=d['manual']==true;d['alert']=d['manual']==true&&d['alert']==true;
        d['active']=d['active']==true;
        if(widget.entry==null&&next.isBefore(wallClock(DateTime.now()))){
          if(!mounted)return;
          final proceed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Termin z przeszłości'),content:const Text('Reguła może utworzyć również zaległe pozycje budżetu. Kontynuować?'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Utwórz regułę'))]));
          if(proceed!=true)return;
        }
      }
      if(k=='shopping'&&d['unit_price']!=null)quantityMilli(d['quantity']);
      if(k=='budget'){if(d['flow']=='Przychód'){d['status']=d['status']=='Opłacone'?'Zatwierdzona':d['status']=='Do zapłaty'?'Do zatwierdzenia':d['status'];}else{d['status']=d['status']=='Zatwierdzona'?'Opłacone':d['status']=='Do zatwierdzenia'?'Do zapłaty':d['status'];}d['manual']??=true;}
      if(k=='payment'){d['flow']='Wydatek';d['repeat']??='Nie';d['manual']??=true;}
      if(k=='note'&&widget.entry?.data['body']!=d['body'])d.remove('body_html');
      if(d['date']!=widget.entry?.data['date']||d['alert']!=widget.entry?.data['alert']||d['lead']!=widget.entry?.data['lead']){d.remove('notified');d.remove('snooze');}
      String id=widget.entry?.id??newId();
      Json payload;Entry? expected=widget.entry;
      if(k=='work_shift'){
        id=derived(['work_shift',d['work_day']]);if(widget.entry!=null&&id!=widget.entry!.id)throw const FormatException('Aby przenieść zmianę, usuń stary dzień i utwórz nowy.');
        final existing=m.all.where((e)=>e.id==id).toList();if(expected==null&&existing.isNotEmpty)throw const FormatException('Ten dzień ma już wpis. Otwórz go w grafiku lub koszu.');
        final v=shiftData(d['work_day'] as String,d['shift_type'] as String,d['start'] as String,d['finish'] as String,d['alert']==true,d['lead'] as int,d['body'] as String);
        if(d['date']==v['date']&&d['alert']==v['alert']&&d['lead']==v['lead'])for(final x in ['notified','snooze']){if(d.containsKey(x))v[x]=d[x];}
        payload=record(k,v);
        // Existing permanent tombstone may be reused for a day; use its current version.
        final old=(await m.store.values())[id];
        if(expected==null&&isPurged(old))expected=Entry(id,old!);
      }else{payload=record(k,d,links:widget.entry?.links??{});}
      await m.save(id,payload,expected:expected,compare:true);
      if(mounted)Navigator.pop(context);
    }catch(e){if(mounted)setState(()=>error=e is FormatException?e.message:e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.entry==null?'Dodaj · ${module(k).title}':'Edytuj wpis'),actions:[TextButton(onPressed:busy?null:save,child:const Text('Zapisz'))]),
    body:ListView(padding:const EdgeInsets.fromLTRB(18,12,18,40),children:[
      if(k=='budget_plan')const Padding(padding:EdgeInsets.only(bottom:12),child:Text('Reguła tworzy przyszłe wpisy w budżecie. Automatyczny zapis jako opłacone nie wykonuje przelewu i nie potwierdza płatności w banku.')),
      if(k=='note'&&(widget.entry?.data['body_html']??'')!='')const Padding(padding:EdgeInsets.only(bottom:12),child:Text('Notatkę można edytować jako tekst. Zmiana tekstu usuwa formatowanie HTML z wersji synchronizowanej.')),
      if(widget.entry?.links.isNotEmpty==true)const Padding(padding:EdgeInsets.only(bottom:12),child:Text('Wpis jest powiązany z innymi danymi. Powiązania zostaną zachowane.')),
      for(final f in fs)Padding(padding:const EdgeInsets.only(bottom:14),child:input(f)),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      const SizedBox(height:10),FilledButton(onPressed:busy?null:save,child:Text(busy?'Zapisywanie…':'Zapisz wpis'))
    ]));
}
