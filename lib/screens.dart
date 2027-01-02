import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'protocol.dart';
import 'store.dart';
import 'model.dart';
import 'editor.dart';
import 'settings.dart';
import 'scan_screen.dart';
import 'scan_data.dart';
import 'update_screen.dart';
import 'mail_screen.dart';
import 'ai_screen.dart';
import 'widget_settings.dart';
import 'calendar_screen.dart';
import 'organizer_query.dart';

void message(BuildContext c,String text){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(text)));}
Future<bool> confirm(BuildContext c,String title,String body) async=>await showDialog<bool>(context:c,builder:(ctx)=>AlertDialog(title:Text(title),content:Text(body),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Potwierdź'))]))??false;
Future<void> safe(BuildContext c,Future<void> Function() task) async{try{await task();}catch(e){if(c.mounted)message(c,e is FormatException?e.message:e.toString());}}
Future<void> web(BuildContext c,String url) async{
  final u=Uri.tryParse(url);if(u==null||!['https','http'].contains(u.scheme)||u.host.isEmpty){message(c,'Nieprawidłowy adres strony.');return;}
  if(!await launchUrl(u,mode:LaunchMode.externalApplication)&&c.mounted)message(c,'Nie można otworzyć strony.');
}
class Home extends StatefulWidget {
  final Model model;
  const Home({super.key,required this.model});
  @override State<Home> createState()=>_HomeState();
}
class _HomeState extends State<Home>{
  int page=0;
  Model get m=>widget.model;
  void goModule(String k)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>k=='scan'?ScanPage(model:m):ModulePage(model:m,kind:k)));
  Future<void> quickAdd() async{
    final k=await showModalBottomSheet<String>(context:context,showDragHandle:true,builder:(c)=>ListView(shrinkWrap:true,padding:const EdgeInsets.only(bottom:24),children:[
      const Padding(padding:EdgeInsets.symmetric(horizontal:20,vertical:8),child:Text('Co chcesz dodać?',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700))),
      for(final mod in modules.where((x)=>m.enabled.contains(x.kind)&&(fields.containsKey(x.kind)||x.kind=='scan')))ListTile(leading:Icon(mod.icon,color:mod.color),title:Text(mod.title),onTap:()=>Navigator.pop(c,mod.kind))
    ]));
    if(k!=null&&mounted){if(k=='scan'){await openScanEditor(context,m);}else{await showEditor(context,m,k);}}
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(context,_)=>Scaffold(
    appBar:AppBar(title:Text(['Personal Assistant','Moduły','','Szukaj','Ustawienia'][page]),actions:[
      if(page==0||page==1)IconButton(tooltip:m.sync.state,icon:Icon(m.sync.connected?Icons.cloud_done_outlined:Icons.cloud_off_outlined,color:m.sync.connected?Theme.of(context).colorScheme.primary:null),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SyncPage(model:m)))),
      IconButton(tooltip:'Powiadomienia',icon:Badge(isLabelVisible:m.visible.any((e)=>due(e)!=null&&!due(e)!.isAfter(DateTime.now())),label:Text('${m.visible.where((e)=>due(e)!=null&&!due(e)!.isAfter(DateTime.now())).length}'),child:const Icon(Icons.notifications_none_rounded)),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>DuePage(model:m))))]),
    body:IndexedStack(index:page,children:[Dashboard(model:m,open:goModule),ModuleGrid(model:m,open:goModule),const SizedBox(),SearchPage(model:m),SettingsList(model:m)]),
    bottomNavigationBar:NavigationBar(selectedIndex:page,onDestinationSelected:(i){if(i==2){quickAdd();}else{setState(()=>page=i);}},destinations:[
      const NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home_rounded),label:'Pulpit'),
      const NavigationDestination(icon:Icon(Icons.grid_view_rounded),label:'Moduły'),
      NavigationDestination(icon:CircleAvatar(radius:20,backgroundColor:Theme.of(context).colorScheme.primary,child:const Icon(Icons.add,color:Colors.white)),label:'Dodaj'),
      const NavigationDestination(icon:Icon(Icons.search),label:'Szukaj'),
      const NavigationDestination(icon:Icon(Icons.settings_outlined),label:'Ustawienia'),
    ])));
}
class Dashboard extends StatelessWidget{
  final Model model;final void Function(String) open;
  const Dashboard({super.key,required this.model,required this.open});
  @override Widget build(BuildContext c){
    final m=model,now=DateTime.now(),scheme=Theme.of(c).colorScheme;
    final date=DateFormat('EEEE, d MMMM yyyy','pl_PL').format(now);
    final shifts=m.items('work_shift').where((e)=>e.data['work_day']==dayStamp(now)).toList();
    final list=m.upcoming.take(4).toList();
    final mods=[...modules.where((v)=>m.enabled.contains(v.kind)&&m.favorites.contains(v.kind)),...modules.where((v)=>m.enabled.contains(v.kind)&&!m.favorites.contains(v.kind))];
    final favEntries=m.visible.where((e)=>m.favorites.contains(e.id)).toList();
    return RefreshIndicator(onRefresh:() async{await m.sync.sync(force:true);await m.reload();},child:ListView(padding:const EdgeInsets.fromLTRB(18,8,18,24),children:[
      Text(m.name.isEmpty?'Dzień dobry!':'Dzień dobry, ${m.name}!',style:Theme.of(c).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),
      const SizedBox(height:5),Text(m.sync.state,style:TextStyle(color:scheme.onSurfaceVariant)),
      if(m.updates.available)Card(child:ListTile(leading:Icon(Icons.system_update,color:scheme.primary),title:Text('Dostępna wersja ${m.updates.release!.version}'),subtitle:const Text('Sprawdź zmiany i zainstaluj aktualizację'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>UpdatesPage(model:m))))),
      const SizedBox(height:18),
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:LinearGradient(colors:[scheme.primary,const Color(0xff183c90)],begin:Alignment.topLeft,end:Alignment.bottomRight)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(date,style:const TextStyle(color:Colors.white70,fontWeight:FontWeight.w600)),
        const SizedBox(height:14),
        Text(m.enabled.contains('work_shift')&&shifts.isNotEmpty?shifts.first.title:'Twój dzień',style:const TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w800)),
        const SizedBox(height:7),Text('${m.visible.where((e)=>e.kind=='task'&&!done(e)).length} zadań do wykonania  •  ${m.visible.where((e)=>e.kind=='event'&&(e.data['date']??'').toString().startsWith(dayStamp(now))).length} wydarzeń dzisiaj',style:const TextStyle(color:Colors.white)),
      ])),
      if(m.dashboardWidgets)...[const SizedBox(height:16),Text('Moje widżety',style:Theme.of(c).textTheme.titleLarge),WidgetCards(model:m)],
      const SizedBox(height:22),Text('Najbliższe',style:Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w800)),
      const SizedBox(height:8),
      if(list.isEmpty)Card(child:Padding(padding:const EdgeInsets.all(20),child:Text('Brak najbliższych wpisów. Dodaj coś przyciskiem +.',style:TextStyle(color:scheme.onSurfaceVariant))))
      else Card(child:Column(children:[for(final e in list)EntryTile(model:m,entry:e,compact:true)])),
      if(favEntries.isNotEmpty)...[const SizedBox(height:22),Text('Ulubione wpisy',style:Theme.of(c).textTheme.titleLarge),Card(child:Column(children:[for(final e in favEntries)EntryTile(model:m,entry:e,compact:true)]))],
      const SizedBox(height:22),Text('Szybki dostęp',style:Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w800)),const SizedBox(height:10),
      if(mods.isEmpty)const Text('Włącz moduły w ustawieniach.'),
      GridView.builder(physics:const NeverScrollableScrollPhysics(),shrinkWrap:true,itemCount:mods.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:1.04),itemBuilder:(c,i)=>ModuleTile(mod:mods[i],model:m,open:open))
    ]));
  }
}
class ModuleTile extends StatelessWidget{
  final Module mod;final Model model;final void Function(String) open;
  const ModuleTile({super.key,required this.mod,required this.model,required this.open});
  @override Widget build(BuildContext c)=>Card(margin:EdgeInsets.zero,clipBehavior:Clip.antiAlias,child:InkWell(onTap:()=>open(mod.kind),onLongPress:() async{
    final list=model.favorites;
    if(list.contains(mod.kind)){list.remove(mod.kind);}else{list.add(mod.kind);}
    await model.change('favorites',list);if(c.mounted)message(c,'Zmieniono ulubione.');
  },child:Stack(children:[
    if(model.favorites.contains(mod.kind))const Positioned(top:8,right:8,child:Icon(Icons.star_rounded,size:16,color:Color(0xffedb329))),
    Padding(padding:const EdgeInsets.all(7),child:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
      Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:mod.color.withOpacity(.12),borderRadius:BorderRadius.circular(16)),child:Icon(mod.icon,color:mod.color,size:26)),const SizedBox(height:7),
      Text(mod.title,textAlign:TextAlign.center,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600,fontSize:12))
    ])))
  ])));
}
class ModuleGrid extends StatelessWidget {
  final Model model;final void Function(String) open;
  const ModuleGrid({super.key,required this.model,required this.open});
  @override Widget build(BuildContext c){
    final mods=modules.where((m)=>model.enabled.contains(m.kind)).toList();
    return GridView.builder(padding:const EdgeInsets.all(18),itemCount:mods.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,mainAxisSpacing:12,crossAxisSpacing:12),itemBuilder:(c,i)=>ModuleTile(mod:mods[i],model:model,open:open));
  }
}
class SearchPage extends StatefulWidget{
  final Model model;const SearchPage({super.key,required this.model});
  @override State<SearchPage> createState()=>_SearchPageState();
}
class _SearchPageState extends State<SearchPage>{
  final query=TextEditingController();
  String filter='all',status='all',sort='title';
  DateFilter dates=DateFilter.any;
  bool favoriteOnly=false,expanded=false;
  @override void dispose(){query.dispose();super.dispose();}
  @override Widget build(BuildContext c){
    final m=widget.model,now=DateTime.now();
    final currentFilter=m.enabled.contains(filter)?filter:'all';
    final active=query.text.trim().isNotEmpty||currentFilter!='all'||status!='all'||dates!=DateFilter.any||favoriteOnly;
    bool matches(Json d)=>organizerMatches(d,query.text,privacy:m.privacy)&&matchesDateFilter(entryDate(d),dates,now);
    bool statusMatches(Entry e)=>status=='all'||(status=='done'?completedStatuses:openStatuses).contains(e.data['status']);
    final results=active?m.visible.where((e)=>(currentFilter=='all'||e.kind==currentFilter)&&(!favoriteOnly||m.favorites.contains(e.id))&&statusMatches(e)&&matches(e.data)).toList():<Entry>[];
    final scans=active&&m.enabled.contains('scan')&&(currentFilter=='all'||currentFilter=='scan')&&!favoriteOnly&&status=='all'?m.scans.where((s)=>matches(s.data)).toList():<ScanDocument>[];
    int compare(String a,Json ad,String b,Json bd){
      if(sort=='date'){
        final x=entryDate(ad),y=entryDate(bd);
        if(x==null&&y!=null)return 1;
        if(x!=null&&y==null)return -1;
        if(x!=null&&y!=null){final order=x.compareTo(y);if(order!=0)return order;}
      }
      return normalizeSearch(a).compareTo(normalizeSearch(b));
    }
    // A single sorted collection keeps scans and ordinary entries in the same order.
    final items=<({String title,Json data,Widget tile})>[
      for(final e in results)(title:e.title,data:e.data,tile:EntryTile(model:m,entry:e)),
      for(final scan in scans)(title:scan.title,data:scan.data,tile:ScanTile(model:m,scan:scan)),
    ]..sort((a,b)=>compare(a.title,a.data,b.title,b.data));
    void reset(){setState((){query.clear();filter='all';status='all';dates=DateFilter.any;favoriteOnly=false;sort='title';});}
    return ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
      TextField(controller:query,decoration:InputDecoration(hintText:'Szukaj we wpisach',prefixIcon:const Icon(Icons.search),suffixIcon:query.text.isEmpty?null:IconButton(tooltip:'Wyczyść',onPressed:()=>setState(query.clear),icon:const Icon(Icons.clear))),onChanged:(_)=>setState((){})),
      const SizedBox(height:10),
      DropdownButtonFormField<String>(value:currentFilter,isExpanded:true,decoration:const InputDecoration(labelText:'Moduł'),items:[
        const DropdownMenuItem(value:'all',child:Text('Wszystkie aktywne moduły')),
        for(final mod in modules.where((v)=>m.enabled.contains(v.kind)&&(fields.containsKey(v.kind)||v.kind=='scan')))DropdownMenuItem(value:mod.kind,child:Text(mod.title)),
      ],onChanged:(v)=>setState(()=>filter=v??'all')),
      const SizedBox(height:8),
      Wrap(spacing:8,runSpacing:4,children:[
        FilterChip(label:const Text('Ulubione'),avatar:const Icon(Icons.star_outline,size:18),selected:favoriteOnly,onSelected:(v)=>setState(()=>favoriteOnly=v)),
        FilterChip(label:const Text('Filtry i sortowanie'),avatar:const Icon(Icons.tune,size:18),selected:expanded,onSelected:(v)=>setState(()=>expanded=v)),
        if(active)ActionChip(label:const Text('Wyczyść filtry'),onPressed:reset),
      ]),
      if(expanded)...[
        const SizedBox(height:6),
        DropdownButtonFormField<String>(value:status,isExpanded:true,decoration:const InputDecoration(labelText:'Status'),items:const [
          DropdownMenuItem(value:'all',child:Text('Dowolny')),DropdownMenuItem(value:'open',child:Text('Niezakończone')),DropdownMenuItem(value:'done',child:Text('Zakończone / opłacone')),
        ],onChanged:(v)=>setState(()=>status=v??'all')),
        const SizedBox(height:8),
        DropdownButtonFormField<DateFilter>(value:dates,isExpanded:true,decoration:const InputDecoration(labelText:'Data'),items:const [
          DropdownMenuItem(value:DateFilter.any,child:Text('Dowolna')),DropdownMenuItem(value:DateFilter.today,child:Text('Dzisiaj')),DropdownMenuItem(value:DateFilter.nextSeven,child:Text('Najbliższe 7 dni (z dzisiaj)')),DropdownMenuItem(value:DateFilter.noDate,child:Text('Bez daty')),
        ],onChanged:(v)=>setState(()=>dates=v??DateFilter.any)),
        const SizedBox(height:8),
        DropdownButtonFormField<String>(value:sort,isExpanded:true,decoration:const InputDecoration(labelText:'Sortuj'),items:const [
          DropdownMenuItem(value:'title',child:Text('Nazwa A–Z')),DropdownMenuItem(value:'date',child:Text('Data rosnąco (bez daty na końcu)')),
        ],onChanged:(v)=>setState(()=>sort=v??'title')),
      ],
      const SizedBox(height:16),
      if(active)Text('Wyniki: ${items.length}',style:Theme.of(c).textTheme.titleMedium),
      if(!active||items.isEmpty)Padding(padding:const EdgeInsets.all(22),child:Text(active?'Brak pasujących wpisów.':'Wpisz frazę lub wybierz filtr. Polskie znaki nie są wymagane. Wyszukiwanie działa offline.',textAlign:TextAlign.center)),
      for(final item in items)item.tile,
    ]);
  }
}
class ModulePage extends StatefulWidget{
  final Model model;final String kind;
  const ModulePage({super.key,required this.model,required this.kind});
  @override State<ModulePage> createState()=>_ModulePageState();
}
class _ModulePageState extends State<ModulePage>{
  late DateTime month;
  String get k=>widget.kind;Model get m=>widget.model;
  @override void initState(){super.initState();final n=DateTime.now();month=DateTime(n.year,n.month);}
  void changeMonth(int delta)=>setState((){month=DateTime(month.year,month.month+delta);});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_) {
    if(k=='event'||k=='work_shift')return CalendarPage(model:m,kind:k);
    final rows=m.items(k);
    final display=k=='budget'?m.active.where((e)=>['budget','payment'].contains(e.kind)&&(e.data['date']??'').toString().startsWith(dayStamp(month).substring(0,7))).toList():rows;
    return Scaffold(appBar:AppBar(title:Text(module(k).title),actions:[IconButton(tooltip:'Ulubiony moduł',icon:Icon(m.favorites.contains(k)?Icons.star_rounded:Icons.star_border,color:m.favorites.contains(k)?Colors.amber:null),onPressed:() async {if(m.favorites.contains(k)){m.favorites.remove(k);}else{m.favorites.add(k);}await m.change('favorites',m.favorites);})]),
      floatingActionButton:fields.containsKey(k)?FloatingActionButton(onPressed:()=>showEditor(c,m,k,day:null),child:const Icon(Icons.add)):null,
      body:k=='mail'?MailPanel(model:m):k=='ai'?AiPanel(model:m):ListView(padding:const EdgeInsets.fromLTRB(16,6,16,92),children:[
        if(k=='budget')monthBar(c),
          if(k=='budget')...[
            budget(c,display),
            if(m.enabled.contains('scan'))Card(child:ListTile(leading:Icon(module('scan').icon,color:module('scan').color),title:const Text('Skanuj paragon'),subtitle:const Text('Rozpoznaj tekst i zatwierdź wydatek'),trailing:const Icon(Icons.chevron_right),onTap:()=>openScanEditor(c,m,initialType:'Paragon'))),
            if(m.enabled.contains('budget_plan'))Card(child:ListTile(leading:Icon(module('budget_plan').icon,color:module('budget_plan').color),title:const Text('Stałe opłaty i subskrypcje'),subtitle:Text('${m.items('budget_plan').where((e)=>e.data['active']==true).length} aktywnych reguł'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ModulePage(model:m,kind:'budget_plan'))))),
          ],
          if(k=='budget_plan')...[
            const Padding(padding:EdgeInsets.all(12),child:Text('Subskrypcje, raty i rachunki powtarzalne. Pozycje są dodawane do budżetu także offline, podczas działania aplikacji.')),
            if(m.planStatus.isNotEmpty)Text(m.planStatus,style:TextStyle(color:Theme.of(c).colorScheme.error)),
            OutlinedButton.icon(onPressed:()=>safe(c,m.refreshPlans),icon:const Icon(Icons.sync),label:const Text('Przelicz stałe opłaty')),
          ],
          if(k=='shopping'&&rows.isNotEmpty)Card(child:Padding(padding:const EdgeInsets.all(16),child:Text('Koszt produktów z ceną: ${m.privacy?'ukryty':money(rows.fold<double>(0,(n,e)=>n+(shoppingCost(e.data)??0)))}'))),
          if(display.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('Nie ma jeszcze wpisów.'))),
          for(final e in display)EntryTile(model:m,entry:e),
      ]));
  });
  Widget monthBar(BuildContext c)=>Row(children:[IconButton(onPressed:()=>changeMonth(-1),icon:const Icon(Icons.chevron_left)),Expanded(child:Text(DateFormat('LLLL yyyy','pl_PL').format(month),textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:18))),IconButton(onPressed:()=>changeMonth(1),icon:const Icon(Icons.chevron_right))]);
  Widget budget(BuildContext c,List<Entry> rows){
    double inc=0,exp=0,pending=0,incoming=0;for(final e in rows){final a=(e.data['amount'] as num? ?? 0).toDouble();if(e.data['flow']=='Przychód'){if(done(e)){inc+=a;}else{incoming+=a;}}else{if(done(e)){exp+=a;}else{pending+=a;}}}
    final fraction=inc<=0?0.0:(exp/inc).clamp(0,1).toDouble();
    String f(double x)=>m.privacy?'••••':money(x);
    return Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
      Row(children:[SizedBox(width:112,height:112,child:Stack(alignment:Alignment.center,children:[SizedBox.expand(child:CircularProgressIndicator(value:fraction,strokeWidth:10,backgroundColor:Theme.of(c).colorScheme.surfaceContainerHighest,color:Colors.green)),Column(mainAxisSize:MainAxisSize.min,children:[const Text('Pozostało',style:TextStyle(fontSize:12)),Text(f(inc-exp),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:13))])])),const SizedBox(width:18),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Przychody'),Text(f(inc),style:const TextStyle(fontWeight:FontWeight.bold,color:Colors.green)),const SizedBox(height:4),const Text('Wydatki'),Text(f(exp),style:const TextStyle(fontWeight:FontWeight.bold,color:Colors.redAccent)),const SizedBox(height:4),const Text('Do zapłaty'),Text(f(pending),style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:4),const Text('Oczekujące wpływy'),Text(f(incoming),style:const TextStyle(fontWeight:FontWeight.bold))]))]),
      if(m.enabled.contains('budget_goal'))...[
        const SizedBox(height:18),const Divider(),Align(alignment:Alignment.centerLeft,child:Text('Cele oszczędnościowe',style:Theme.of(c).textTheme.titleMedium)),
        for(final e in m.items('budget_goal'))EntryTile(model:m,entry:e,compact:true)
      ]
    ])));
  }

}
class EntryTile extends StatelessWidget{
  final Model model;final Entry entry;final bool compact;
  const EntryTile({super.key,required this.model,required this.entry,this.compact=false});
  @override Widget build(BuildContext c){
    final e=entry,d=e.data,mod=module(e.kind);
    final check=['task','shopping','payment','budget'].contains(e.kind)&&!e.deleted;
    final amount=d['amount']??d['unit_price'];
    final details=[if(e.kind=='budget_plan')d['active']==true?'Aktywna':'Wstrzymana / zakończona',if(e.kind=='budget_plan')d['next']??'',if((d['date']??'').toString().isNotEmpty)d['date'],if((d['category']??'').toString().isNotEmpty)d['category'],if(amount is num)model.privacy?'••••':money(amount),if(e.kind=='budget_goal')model.privacy?'••••':money((d['target_cents'] as num? ?? 0)/100),if(d['status']!=null)d['status']].join(' · ');
    final tile=ListTile(dense:compact,leading:Container(width:40,height:40,decoration:BoxDecoration(color:mod.color.withOpacity(.12),borderRadius:BorderRadius.circular(13)),child:Icon(mod.icon,color:mod.color)),title:Text(e.title,style:TextStyle(fontWeight:FontWeight.w600,decoration:done(e)&&e.kind!='payment'?TextDecoration.lineThrough:null),maxLines:2,overflow:TextOverflow.ellipsis),
      subtitle:details.isEmpty?null:Text(details,maxLines:2,overflow:TextOverflow.ellipsis),
      trailing:check?Checkbox(value:done(e),onChanged:(_)=>safe(c,()=>model.toggleDone(e))):Icon(Icons.chevron_right,color:Theme.of(c).colorScheme.onSurfaceVariant),
      onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>EntryPage(model:model,id:e.id))));
    return compact?tile:Card(child:tile);
  }
}
class EntryPage extends StatefulWidget{
  final Model model;final String id;const EntryPage({super.key,required this.model,required this.id});
  @override State<EntryPage> createState()=>_EntryPageState();
}
class _EntryPageState extends State<EntryPage>{
  Model get m=>widget.model;bool busy=false;
  Future<void> savings(Entry e,bool withdraw) async{
    final amount=TextEditingController();
    final result=await showDialog<String>(context:context,builder:(c)=>AlertDialog(title:Text(withdraw?'Wypłata z celu':'Wpłata na cel'),content:TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Kwota PLN')),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(c,amount.text),child:const Text('Zapisz'))]));
    amount.dispose();if(result==null||!mounted)return;
    await safe(context,() async{
      final n=double.tryParse(result.replaceAll(',','.'));
      if(n==null||!n.isFinite||n<=0||n>100000000)throw const FormatException('Podaj poprawną kwotę.');
      final cents=(n*100).round(),d=e.data,h=List<dynamic>.from(d['history']??[]);
      final old=h.fold<int>(0,(a,v)=>a+(v['cents'] as int));
      if(cents<=0||withdraw&&cents>old||!withdraw&&old+cents>10000000000)throw const FormatException('Nieprawidłowa kwota.');
      h.add({'cents':withdraw?-cents:cents,'when':stamp(DateTime.now()),'memo':''});d['history']=h;
      await m.save(e.id,record(e.kind,d,links:e.links),expected:e,compare:true);
    });
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_){
    final found=m.all.where((e)=>e.id==widget.id).toList();
    if(found.isEmpty)return Scaffold(appBar:AppBar(title:const Text('Wpis')),body:const Center(child:Text('Wpis nie jest już dostępny.')));
    final e=found.first,d=e.data,mod=module(e.kind),fav=m.favorites.contains(e.id);
    final readOnly=!fields.containsKey(e.kind);
    return Scaffold(appBar:AppBar(title:Text(mod.title),actions:[IconButton(onPressed:() async{if(fav){m.favorites.remove(e.id);}else{m.favorites.add(e.id);}await m.change('favorites',m.favorites);},icon:Icon(fav?Icons.star_rounded:Icons.star_border,color:fav?Colors.amber:null))]),
      body:ListView(padding:const EdgeInsets.all(18),children:[
        Icon(mod.icon,size:48,color:mod.color),const SizedBox(height:10),Text(e.title,style:Theme.of(c).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.bold)),const SizedBox(height:10),
        if(e.deleted)const Text('W koszu'),
        for(final key in ['date','end','category','status','place','quantity','phone','email','birthday','destination','vehicle_name','registration','subject','next','repeat'])if((d[key]??'').toString().isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:5),child:Text('${{'date':'Termin','end':'Koniec','category':'Kategoria','status':'Status','place':'Miejsce','quantity':'Ilość','phone':'Telefon','email':'E-mail','birthday':'Urodziny','destination':'Kierunek','vehicle_name':'Pojazd','registration':'Rejestracja','subject':'Przedmiot','next':'Następna płatność','repeat':'Cykl'}[key]}: ${d[key]}')),
        if(d['amount'] is num||d['unit_price'] is num)Text(m.privacy?'Kwota ukryta':money((d['amount']??d['unit_price']) as num),style:Theme.of(c).textTheme.titleLarge),
        if(d['target'] is String&&(d['target'] as String).startsWith('http'))TextButton.icon(onPressed:()=>web(c,d['target'] as String),icon:const Icon(Icons.open_in_new),label:const Text('Otwórz stronę')),
        if(d['body']!=null&&d['body']!='')Card(child:Padding(padding:const EdgeInsets.all(16),child:SelectableText(d['body'].toString()))),
        if(d['checklist'] is String&&(d['checklist'] as String).isNotEmpty)Card(child:Padding(padding:const EdgeInsets.all(16),child:Text(d['checklist'] as String))),
        if(e.kind=='budget_plan')...[
          const SizedBox(height:12),
          Text(d['active']==true?'Aktywna reguła':'Wstrzymana / zakończona',style:Theme.of(c).textTheme.titleMedium),
          Text(d['manual']!=false?'Płatność wymaga ręcznego potwierdzenia.':'Automatyczny wpis w budżecie, nie przelew bankowy.'),
          if(!e.deleted)OutlinedButton.icon(onPressed:()=>safe(c,() async{
            final active=d['active']==true;
            if(await confirm(c,active?'Wstrzymać naliczanie?':'Wznowić naliczanie?',active?'Wcześniejsze pozycje pozostaną w budżecie.':'Reguła wznowi się od najbliższego przyszłego terminu, bez doliczania okresu wstrzymania.'))await m.togglePlan(e);
          }),icon:Icon(d['active']==true?Icons.pause_circle_outline:Icons.play_circle_outline),label:Text(d['active']==true?'Wstrzymaj':'Wznów')),
          const SizedBox(height:12),Text('Utworzone pozycje',style:Theme.of(c).textTheme.titleMedium),
          for(final payment in m.items('payment').where((p)=>p.links['plan_id']==e.id).toList().reversed.take(40))EntryTile(model:m,entry:payment,compact:true),
          if(m.items('payment').where((p)=>p.links['plan_id']==e.id).length>40)const Text('Ostatnie 40 pozycji. Pełna historia znajduje się w płatnościach.'),
        ],
        if(e.kind=='budget_goal')...[
          Builder(builder:(c){final history=d['history'] as List? ?? [],n=history.fold<int>(0,(a,v)=>a+(v['cents'] as int)),target=d['target_cents'] as int? ?? 1;return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(m.privacy?'Kwota ukryta':'${money(n/100)} z ${money(target/100)}'),const SizedBox(height:8),LinearProgressIndicator(value:(n/max(target,1)).clamp(0,1).toDouble()),if(!e.deleted)Row(children:[Expanded(child:OutlinedButton(onPressed:()=>savings(e,false),child:const Text('Wpłać'))),const SizedBox(width:8),Expanded(child:OutlinedButton(onPressed:()=>savings(e,true),child:const Text('Wypłać')))]),
          if(!m.privacy)for(final h in history.reversed)ListTile(dense:true,title:Text(money((h['cents'] as int)/100)),subtitle:Text(h['when'].toString()))]);})
        ],
        if(e.kind=='note'||e.kind=='journal')...[
          const SizedBox(height:12),Text('Zdjęcia na tym urządzeniu',style:Theme.of(c).textTheme.titleMedium),
          const Text('Zdjęcia są lokalne; nie są wysyłane do Firebase.'),
          FutureBuilder(future:m.store.photoRows(e.id),builder:(c,s)=>Column(children:[
            for(final r in s.data??<Map<String,Object?>>[])Padding(padding:const EdgeInsets.only(top:10),child:Row(children:[Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(12),child:Image.file(File(r['path'] as String),height:170,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Text('Brak pliku')))),
              IconButton(tooltip:'Usuń zdjęcie',onPressed:()=>safe(c,() async{if(!await confirm(c,'Usuń zdjęcie?','Zdjęcie zostanie usunięte z telefonu.'))return;await m.store.removePhoto(r['id'] as String);final f=File(r['path'] as String);if(await f.exists())await f.delete();if(mounted)setState((){});}),icon:const Icon(Icons.delete_outline))])),
          ])),
          if(!e.deleted)OutlinedButton.icon(onPressed:busy?null:() async{setState(()=>busy=true);await safe(c,()=>m.files.takePhoto(e.id));if(mounted)setState(()=>busy=false);},icon:const Icon(Icons.camera_alt_outlined),label:const Text('Zrób zdjęcie'))
        ],
        const SizedBox(height:18),
        if(!e.deleted)...[
          if(!readOnly)FilledButton.icon(onPressed:()=>showEditor(c,m,e.kind,entry:e),icon:const Icon(Icons.edit),label:const Text('Edytuj')),
          if(due(e)!=null&&!due(e)!.isAfter(DateTime.now()))ReminderActions(model:m,entry:e),
          if(!readOnly)TextButton.icon(onPressed:() async{if(await confirm(c,'Przenieść do kosza?','Wpis zniknie także z aktywnych list na innych zsynchronizowanych urządzeniach.')&&c.mounted)await safe(c,() async{await m.save(e.id,{...e.value,'deleted':true},expected:e,compare:true);if(c.mounted)Navigator.pop(c);});},icon:const Icon(Icons.delete_outline),label:const Text('Przenieś do kosza'))
        ]else...[
          FilledButton(onPressed:()=>safe(c,()=>m.save(e.id,{...e.value,'deleted':false},expected:e,compare:true)),child:const Text('Przywróć')),
          TextButton(onPressed:() async{if(await confirm(c,'Usunąć trwale?','Znacznik usunięcia zostanie wysłany również do innych urządzeń.')&&c.mounted)await safe(c,() async{await m.save(e.id,purged,expected:e,compare:true);for(final r in await m.store.photoRows(e.id)){await m.store.removePhoto(r['id'] as String);final f=File(r['path'] as String);if(await f.exists())await f.delete();}if(c.mounted)Navigator.pop(c);});},child:const Text('Usuń trwale'))
        ]
      ]));
  });
}
class ReminderActions extends StatelessWidget{
  final Model model;final Entry entry;
  const ReminderActions({super.key,required this.model,required this.entry});
  Future<void> chooseSnooze(BuildContext c) async{
    final minutes=await showModalBottomSheet<int>(context:c,showDragHandle:true,isScrollControlled:true,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[
      const Padding(padding:EdgeInsets.all(14),child:Text('Przypomnij ponownie za…',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700))),
      for(final n in [5,10,15,30,60,1440])ListTile(title:Text(n==1440?'24 godziny':n==60?'Godzinę':'$n min'),onTap:()=>Navigator.pop(ctx,n)),
    ])));
    if(minutes!=null&&c.mounted)await safe(c,()=>model.acknowledge(entry,snooze:minutes));
  }
  @override Widget build(BuildContext c)=>Wrap(alignment:WrapAlignment.end,spacing:8,children:[
    TextButton.icon(onPressed:()=>chooseSnooze(c),icon:const Icon(Icons.snooze),label:const Text('Odłóż')),
    TextButton.icon(onPressed:due(entry)?.isAfter(DateTime.now())==true?null:()=>safe(c,()=>model.acknowledge(entry)),icon:const Icon(Icons.check),label:const Text('Potwierdź'))
  ]);
}
class DuePage extends StatefulWidget{
  final Model model;const DuePage({super.key,required this.model});
  @override State<DuePage> createState()=>_DuePageState();
}
class _DuePageState extends State<DuePage>{
  bool future=false;
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:widget.model,builder:(c,_){
    final m=widget.model,now=DateTime.now();
    final pending=m.visible.where((e)=>due(e)!=null).toList()..sort((a,b)=>due(a)!.compareTo(due(b)!));
    final past=pending.where((e)=>!due(e)!.isAfter(now)).toList(),upcoming=pending.where((e)=>due(e)!.isAfter(now)).toList();
    final rows=future?upcoming:past;
    return Scaffold(appBar:AppBar(title:const Text('Przypomnienia')),body:Column(children:[
      Padding(padding:const EdgeInsets.all(14),child:SegmentedButton<bool>(segments:[
        ButtonSegment(value:false,label:Text('Do zrobienia (${past.length})')),
        ButtonSegment(value:true,label:Text('Nadchodzące (${upcoming.length})'))
      ],selected:{future},onSelectionChanged:(v)=>setState(()=>future=v.first))),
      Expanded(child:rows.isEmpty?Center(child:Text(future?'Brak nadchodzących przypomnień.':'Wszystkie aktualne przypomnienia zostały obsłużone.')):ListView(padding:const EdgeInsets.all(16),children:[
        for(final e in rows)Card(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          EntryTile(model:m,entry:e,compact:true),
          Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Text('Termin przypomnienia: ${stamp(due(e)!)}${m.quietEnabled&&m.deliveryTime(e)!=due(e)?' · dostawa po ciszy: ${stamp(m.deliveryTime(e))}':''}',style:Theme.of(c).textTheme.bodySmall)),
          if(!future)Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:ReminderActions(model:m,entry:e))
        ]))
      ]))
    ]));
  });
}
