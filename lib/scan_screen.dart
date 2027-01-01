import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'model.dart';
import 'protocol.dart';
import 'scan_data.dart';
import 'scan_device.dart';

void _toast(BuildContext c,String text){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(text)));}
String _error(Object value)=>value is FormatException?value.message:value.toString();
Future<bool> _ask(BuildContext c,String title,String body) async=>await showDialog<bool>(context:c,builder:(ctx)=>AlertDialog(title:Text(title),content:Text(body),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Potwierdź'))]))??false;
Future<void> openScanEditor(BuildContext c,Model m,{ScanDocument? scan,String initialType='Dokument'}) async{
  await Navigator.push(c,MaterialPageRoute(builder:(_)=>ScanEditor(model:m,existing:scan,initialType:initialType)));
}
class ScanPage extends StatefulWidget{
  final Model model;const ScanPage({super.key,required this.model});
  @override State<ScanPage> createState()=>_ScanPageState();
}
class _ScanPageState extends State<ScanPage>{
  String query='',filter='Wszystkie';
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:widget.model,builder:(c,_){
    final m=widget.model;
    final q=query.toLowerCase().trim();
    final rows=m.scans.where((s)=>(filter=='Wszystkie'||s.type==filter)&&(q.isEmpty||s.data.values.any((v)=>v.toString().toLowerCase().contains(q)))).toList();
    return Scaffold(appBar:AppBar(title:const Text('Skaner')),floatingActionButton:FloatingActionButton.extended(onPressed:()=>openScanEditor(c,m),icon:const Icon(Icons.document_scanner),label:const Text('Nowy skan')),
      body:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,96),children:[
        Card(child:ListTile(leading:Icon(Icons.phone_android,color:Theme.of(c).colorScheme.primary),title:const Text('Dokumenty na tym telefonie'),subtitle:const Text('Zdjęcia i OCR są przechowywane lokalnie. Dane zatwierdzonego wydatku mogą synchronizować się z komputerem.'))),
        const SizedBox(height:12),TextField(decoration:const InputDecoration(hintText:'Szukaj w dokumentach lub OCR',prefixIcon:Icon(Icons.search)),onChanged:(v)=>setState(()=>query=v)),
        const SizedBox(height:8),Wrap(spacing:8,children:[for(final k in ['Wszystkie',...scanTypes])ChoiceChip(label:Text(k),selected:filter==k,onSelected:(_)=>setState(()=>filter=k))]),
        const SizedBox(height:12),
        if(rows.isEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:32),child:Center(child:Text(m.scans.isEmpty?'Dodaj pierwszy dokument lub paragon.':'Brak pasujących skanów.'))),
        for(final scan in rows)ScanTile(model:m,scan:scan),
      ]));
  });
}
class ScanTile extends StatelessWidget{
  final Model model;final ScanDocument scan;const ScanTile({super.key,required this.model,required this.scan});
  @override Widget build(BuildContext c){
    final cents=scan.data['amount_cents'];
    return Card(child:ListTile(
      leading:ClipRRect(borderRadius:BorderRadius.circular(9),child:Image.file(File(scan.path),width:54,height:62,fit:BoxFit.cover,cacheWidth:180,errorBuilder:(_,__,___)=>const SizedBox(width:54,child:Icon(Icons.description_outlined)))),
      title:Text(scan.title,maxLines:2,overflow:TextOverflow.ellipsis),
      subtitle:Text([scan.type,if(scan.data['date']!='')scan.data['date'],if(cents is int)model.privacy?'••••':money(cents/100),if(scan.budgetId!=null)'Dodano do budżetu'].join(' · ')),
      trailing:const Icon(Icons.chevron_right),
      onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ScanDetail(model:model,id:scan.id)))));
  }
}
class ScanEditor extends StatefulWidget{
  final Model model;final ScanDocument? existing;final String initialType;
  const ScanEditor({super.key,required this.model,this.existing,this.initialType='Dokument'});
  @override State<ScanEditor> createState()=>_ScanEditorState();
}
class _ScanEditorState extends State<ScanEditor>{
  late final TextEditingController title,merchant,date,amount,ocr;
  String type='Dokument',category='Inne';
  ScanDraft? draft;
  ScanImage? image;
  RangeValues horizontal=const RangeValues(0,1),vertical=const RangeValues(0,1);
  bool busy=false,cropping=false,staleText=false;
  String status='';
  @override void initState(){
    super.initState();
    final d=widget.existing?.data??{};
    type=scanTypes.contains(d['type'])?d['type'] as String:widget.initialType;
    category=(d['category']??'Inne').toString();
    title=TextEditingController(text:(d['title']??'').toString());
    merchant=TextEditingController(text:(d['merchant']??'').toString());
    date=TextEditingController(text:(d['date']??'').toString());
    amount=TextEditingController(text:d['amount_cents'] is int?centsText(d['amount_cents'] as int):'');
    ocr=TextEditingController(text:(d['text']??'').toString());
  }
  @override void dispose(){for(final c in [title,merchant,date,amount,ocr]){c.dispose();}final d=draft;if(d!=null)unawaited(d.dispose());super.dispose();}
  Future<void> run(Future<void> Function() task) async{
    if(busy)return;
    setState(()=>busy=true);
    try{await task();}catch(e){if(mounted)_toast(context,_error(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  void resetCrop(){horizontal=const RangeValues(0,1);vertical=const RangeValues(0,1);cropping=false;}
  void changedImage(ScanImage? img){image=img;resetCrop();if(ocr.text.trim().isNotEmpty)staleText=true;}
  Future<void> pick(ImageSource source) async=>run(() async{
    draft??=await ScanDraft.create();
    final selected=await draft!.pick(source);
    if(selected!=null&&mounted)setState(()=>changedImage(selected));
  });
  Future<void> recognize() async=>run(() async{
    if(ocr.text.trim().isNotEmpty&&!await _ask(context,'Rozpoznawać ponownie?','Dotychczasowy tekst OCR zostanie zastąpiony. Wpisane pola paragonu pozostaną.'))return;
    if(!mounted)return;
    final text=await draft!.recognize();
    if(!mounted)return;
    if(text.trim().isEmpty){setState(()=>status='Nie wykryto tekstu. Popraw oświetlenie lub kadr.');return;}
    final guess=parseReceipt(text);
    setState((){
      ocr.text=text;staleText=false;
      status='Rozpoznano tekst. Sprawdź propozycje przed zapisem.';
      if(guess.ambiguousTotal)status+=' Kilka różnych kwot — wpisz właściwą.';
      if(guess.ambiguousDate)status+=' Kilka różnych dat — wybierz właściwą.';
      if(type=='Paragon')applyGuess(guess);
    });
  });
  void applyGuess(ReceiptGuess g){
    if(merchant.text.isEmpty&&g.merchant!=null)merchant.text=g.merchant!;
    if(date.text.isEmpty&&g.date!=null)date.text=g.date!;
    if(amount.text.isEmpty&&g.cents!=null)amount.text=centsText(g.cents!);
    if(title.text.isEmpty&&merchant.text.trim().isNotEmpty)title.text='Paragon – ${merchant.text.trim()}';
  }
  Future<void> chooseDate() async{
    final initial=strictDay(date.text)??DateTime.now();
    final d=await showDatePicker(context:context,initialDate:initial,firstDate:DateTime(1900),lastDate:DateTime(2200));
    if(d!=null&&mounted)setState(()=>date.text=dayStamp(d));
  }
  Json form(){
    final moneyValue=amount.text.trim().isEmpty?null:parseMoneyCents(amount.text);
    if(type=='Paragon'&&amount.text.trim().isNotEmpty&&moneyValue==null)throw const FormatException('Podaj kwotę w PLN, np. 48,90.');
    final value=<String,dynamic>{'title':title.text.trim(),'type':type,'merchant':merchant.text.trim(),'date':date.text.trim(),'amount_cents':type=='Paragon'?moneyValue:null,'category':category,'text':ocr.text};
    validateScanData(value);return value;
  }
  Future<void> save() async=>run(() async{
    if(staleText&&!await _ask(context,'Tekst po zmianie obrazu','Kadr został zmieniony po ostatnim OCR. Zapisać obecny tekst mimo to?'))return;
    final data=form();
    if(widget.existing!=null){await widget.model.editScan(widget.existing!,data);}
    else{
      if(image==null)throw const FormatException('Wybierz zdjęcie lub użyj aparatu.');
      if(cropping)throw const FormatException('Najpierw zastosuj lub anuluj kadrowanie.');
      await widget.model.saveScan(image!.path,data);
    }
    if(mounted){setState(()=>busy=false);WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)Navigator.pop(context);});}
  });
  Widget preview(){
    final img=image!;
    return SizedBox(height:320,child:Center(child:FittedBox(fit:BoxFit.contain,child:SizedBox(width:img.width.toDouble(),height:img.height.toDouble(),child:Stack(fit:StackFit.expand,children:[
      Image.file(File(img.path),fit:BoxFit.fill,cacheWidth:1200,errorBuilder:(_,__,___)=>const Center(child:Text('Brak podglądu'))),
      if(cropping)CustomPaint(painter:_CropOverlay(horizontal,vertical))
    ])))));
  }
  Widget cropControls()=>Column(children:[
    const Text('Zakres poziomy (lewo–prawo)'),
    RangeSlider(values:horizontal,onChanged:busy?null:(v){if(v.end-v.start>=.1)setState(()=>horizontal=v);}),
    const Text('Zakres pionowy (góra–dół)'),
    RangeSlider(values:vertical,onChanged:busy?null:(v){if(v.end-v.start>=.1)setState(()=>vertical=v);}),
    Wrap(spacing:8,children:[OutlinedButton(onPressed:busy?null:()=>setState(resetCrop),child:const Text('Anuluj kadr')),FilledButton(onPressed:busy?null:()=>run(() async{final result=await draft!.crop([horizontal.start,vertical.start,horizontal.end,vertical.end]);if(mounted)setState(()=>changedImage(result));}),child:const Text('Zastosuj kadr'))])
  ]);
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(
    appBar:AppBar(title:Text(widget.existing==null?'Nowy skan':'Edytuj dane skanu'),actions:[TextButton(onPressed:busy?null:save,child:const Text('Zapisz'))]),
    body:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,36),children:[
      if(widget.existing==null)...[
        if(image==null)Container(height:160,decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),color:Theme.of(context).colorScheme.surfaceContainerHighest),child:const Column(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(Icons.document_scanner_outlined,size:44),SizedBox(height:10),Text('Wybierz zdjęcie dokumentu')])),
        if(image!=null)Card(child:Padding(padding:const EdgeInsets.all(8),child:preview())),
        const SizedBox(height:10),
        Wrap(spacing:8,runSpacing:8,children:[
          OutlinedButton.icon(onPressed:busy?null:()=>pick(ImageSource.camera),icon:const Icon(Icons.camera_alt_outlined),label:const Text('Aparat')),
          OutlinedButton.icon(onPressed:busy?null:()=>pick(ImageSource.gallery),icon:const Icon(Icons.photo_library_outlined),label:const Text('Galeria')),
          if(image!=null&&!cropping)...[
            OutlinedButton.icon(onPressed:busy?null:()=>run(() async{final result=await draft!.rotate();if(mounted)setState(()=>changedImage(result));}),icon:const Icon(Icons.rotate_right),label:const Text('Obróć')),
            OutlinedButton.icon(onPressed:busy?null:()=>setState(()=>cropping=true),icon:const Icon(Icons.crop),label:const Text('Kadruj')),
            TextButton(onPressed:busy?null:()=>setState(()=>changedImage(draft!.reset())),child:const Text('Oryginał')),
          ],
        ]),
        if(cropping)cropControls(),
      ]else if(widget.existing!.budgetId!=null)const Card(child:Padding(padding:EdgeInsets.all(12),child:Text('Ten skan został już powiązany z budżetem. Edycja danych dokumentu nie zmieni wcześniej zatwierdzonego wydatku.'))),
      const SizedBox(height:14),
      DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'Rodzaj skanu'),items:[for(final v in scanTypes)DropdownMenuItem(value:v,child:Text(v))],onChanged:busy?null:(v){if(v!=null)setState((){type=v;if(type=='Paragon'&&ocr.text.isNotEmpty)applyGuess(parseReceipt(ocr.text));});}),
      const SizedBox(height:12),
      if(widget.existing==null&&image!=null)FilledButton.icon(onPressed:busy||cropping?null:recognize,icon:const Icon(Icons.text_fields),label:Text(busy?'Przetwarzanie…':'Rozpoznaj tekst (OCR)')),
      if(busy)const LinearProgressIndicator(),
      if(status.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Text(status)),
      const SizedBox(height:12),TextField(controller:title,maxLength:200,decoration:const InputDecoration(labelText:'Nazwa skanu')),
      if(type=='Paragon')...[
        TextField(controller:merchant,maxLength:200,decoration:const InputDecoration(labelText:'Sprzedawca')),
        TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Suma brutto (PLN)')),
        const SizedBox(height:12),
        DropdownButtonFormField<String>(value:category,items:[for(final v in {...scanCategories,category})DropdownMenuItem(value:v,child:Text(v))],decoration:const InputDecoration(labelText:'Kategoria wydatku'),onChanged:busy?null:(v)=>setState(()=>category=v??'Inne')),
        if(ocr.text.isNotEmpty)TextButton(onPressed:busy?null:()=>setState(()=>applyGuess(parseReceipt(ocr.text))),child:const Text('Uzupełnij puste pola z tekstu')),
      ],
      const SizedBox(height:12),
      TextField(controller:date,readOnly:true,onTap:busy?null:chooseDate,decoration:InputDecoration(labelText:'Data dokumentu',suffixIcon:Row(mainAxisSize:MainAxisSize.min,children:[IconButton(onPressed:busy?null:()=>setState(date.clear),icon:const Icon(Icons.clear)),const Icon(Icons.calendar_today),const SizedBox(width:12)]))),
      const SizedBox(height:14),TextField(controller:ocr,minLines:4,maxLines:8,maxLength:maxScanText,decoration:const InputDecoration(labelText:'Rozpoznany tekst / notatki'),onChanged:(_){if(staleText)setState(()=>staleText=false);}),
      if(staleText)const Text('Obraz zmieniono od ostatniego OCR. Rozpoznaj tekst ponownie lub popraw go ręcznie.'),
      const SizedBox(height:12),FilledButton(onPressed:busy?null:save,child:const Text('Zapisz lokalnie')),
      const Padding(padding:EdgeInsets.only(top:10),child:Text('Żaden wydatek nie zostanie utworzony automatycznie. Po zapisie paragonu możesz osobno potwierdzić jego dodanie do budżetu.')),
    ])));
}
class _CropOverlay extends CustomPainter{
  final RangeValues x,y;_CropOverlay(this.x,this.y);
  @override void paint(Canvas canvas,Size s){
    final selected=Rect.fromLTRB(x.start*s.width,y.start*s.height,x.end*s.width,y.end*s.height);
    final dark=Path()..fillType=PathFillType.evenOdd..addRect(Offset.zero & s)..addRect(selected);
    canvas.drawPath(dark,Paint()..color=Colors.black54);
    canvas.drawRect(selected,Paint()..color=Colors.white..style=PaintingStyle.stroke..strokeWidth=(s.width/200).clamp(2,20).toDouble());
  }
  @override bool shouldRepaint(covariant _CropOverlay oldDelegate)=>oldDelegate.x!=x||oldDelegate.y!=y;
}
class ScanDetail extends StatefulWidget{
  final Model model;final String id;const ScanDetail({super.key,required this.model,required this.id});
  @override State<ScanDetail> createState()=>_ScanDetailState();
}
class _ScanDetailState extends State<ScanDetail>{
  bool busy=false;
  Future<void> run(Future<void> Function() task) async{
    if(busy)return;setState(()=>busy=true);
    try{await task();}catch(e){if(mounted)_toast(context,_error(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:widget.model,builder:(c,_){
    final m=widget.model,rows=m.scans.where((s)=>s.id==widget.id).toList();
    if(rows.isEmpty)return Scaffold(appBar:AppBar(title:const Text('Skan')),body:const Center(child:Text('Skan nie jest już dostępny.')));
    final scan=rows.first,d=scan.data,cents=d['amount_cents'];
    return Scaffold(appBar:AppBar(title:Text(scan.title),actions:[IconButton(tooltip:'Edytuj dane',onPressed:busy?null:()=>openScanEditor(c,m,scan:scan),icon:const Icon(Icons.edit_outlined))]),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>Scaffold(appBar:AppBar(title:const Text('Podgląd')),body:InteractiveViewer(minScale:.5,maxScale:5,child:Center(child:Image.file(File(scan.path),errorBuilder:(_,__,___)=>const Text('Brak pliku skanu'))))))),child:Image.file(File(scan.path),height:330,fit:BoxFit.contain,cacheWidth:1200,errorBuilder:(_,__,___)=>const SizedBox(height:180,child:Center(child:Text('Brak pliku skanu')))))),
        const SizedBox(height:14),
        Text(scan.type,style:Theme.of(c).textTheme.titleLarge),
        if(d['date']!='')Text('Data: ${d['date']}'),
        if(d['merchant']!='')Text('Sprzedawca: ${d['merchant']}'),
        if(cents is int)Text(m.privacy?'Kwota ukryta':money(cents/100),style:Theme.of(c).textTheme.headlineSmall),
        if(scan.type=='Paragon')Text('Kategoria: ${d['category']}'),
        const SizedBox(height:12),
        if(scan.type=='Paragon'&&scan.budgetId==null)FilledButton.icon(onPressed:busy?null:()=>run(() async{
          final value=scanExpense(d)['data'] as Map;
          if(!await _ask(c,'Zatwierdzić wydatek?','${value['title']}\n${money(value['amount'] as num)} · ${value['date']}\nKategoria: ${value['category']}\nWydatek zostanie zapisany jako opłacony. Nie wykonuje to przelewu.'))return;
          await m.approveScan(scan);if(c.mounted)_toast(c,'Dodano wydatek do budżetu.');
        }),icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('Zatwierdź wydatek w budżecie')),
        if(scan.budgetId!=null)const Card(child:ListTile(leading:Icon(Icons.check_circle_outline,color:Colors.green),title:Text('Wydatek został zapisany'),subtitle:Text('Ten dokument nie utworzy drugiego wydatku. Poprawki do kwoty wykonuj w budżecie.'))),
        OutlinedButton.icon(onPressed:busy?null:()=>run(() async{
          final bytes=await File(scan.path).readAsBytes();
          final path=await FilePicker.platform.saveFile(dialogTitle:'Eksportuj obraz skanu',fileName:'Skan_${scan.id.substring(0,8)}.jpg',bytes:bytes);
          if(path!=null&&c.mounted)_toast(c,'Wyeksportowano obraz poza aplikację.');
        }),icon:const Icon(Icons.file_download_outlined),label:const Text('Eksportuj JPG')),
        const SizedBox(height:16),Row(children:[Expanded(child:Text('Rozpoznany tekst',style:Theme.of(c).textTheme.titleMedium)),IconButton(tooltip:'Kopiuj tekst',onPressed:scan.text.isEmpty?null:() async{await Clipboard.setData(ClipboardData(text:scan.text));if(c.mounted)_toast(c,'Skopiowano tekst.');},icon:const Icon(Icons.copy))]),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:SelectableText(scan.text.isEmpty?'Brak rozpoznanego tekstu.':scan.text))),
        TextButton.icon(onPressed:busy?null:()=>run(() async{if(!await _ask(c,'Usunąć skan?','Zdjęcie i tekst zostaną usunięte z telefonu. Dodany wcześniej wydatek pozostanie w budżecie.'))return;await m.deleteScan(scan);if(c.mounted)Navigator.pop(c);}),icon:const Icon(Icons.delete_outline),label:const Text('Usuń skan'))
      ]));
  });
}
