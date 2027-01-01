import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'model.dart';

const aiProviders={
  'ChatGPT':'https://chatgpt.com/',
  'Gemini':'https://gemini.google.com/',
  'Claude':'https://claude.ai/',
  'Copilot':'https://copilot.microsoft.com/',
  'Perplexity':'https://www.perplexity.ai/'
};
const templates={
  'Zaplanuj dzień':'Pomóż mi zaplanować dzień. Moje priorytety i ograniczenia: ',
  'Lista zadań':'Przygotuj uporządkowaną listę zadań na podstawie poniższych informacji: ',
  'Streszczenie':'Streść poniższy tekst, zachowując kluczowe informacje: ',
  'Wiadomość':'Pomóż mi napisać wiadomość. Cel, odbiorca i styl: '
};
class AiPanel extends StatefulWidget{
  final Model model;
  const AiPanel({super.key,required this.model});
  @override State<AiPanel> createState()=>_AiPanelState();
}
class _AiPanelState extends State<AiPanel>{
  String selected='ChatGPT';
  bool inside=true;
  final prompt=TextEditingController();
  Model get m=>widget.model;
  bool get allowed=>!m.locked&&!m.privacy;
  @override void initState(){super.initState();m.addListener(_hide);_load();}
  Future<void> _load() async{
    try{
      final p=await m.store.pref('ai_provider','ChatGPT'), mode=await m.store.pref('ai_in_app',true);
      if(mounted)setState((){selected=aiProviders.containsKey(p)?p as String:'ChatGPT';inside=mode==true;});
    }catch(_){}
  }
  void _hide(){if(!allowed&&mounted){prompt.clear();}}
  @override void dispose(){m.removeListener(_hide);prompt.dispose();super.dispose();}
  Future<void> launch({bool external=false}) async{
    if(!allowed)return;
    final uri=Uri.parse(aiProviders[selected]!);
    try{
      // Native browser UI, no custom WebView, script injection, network interception,
      // or password access. Unsupported provider logins use explicit external fallback.
      final internal=!external&&inside&&await supportsLaunchMode(LaunchMode.inAppBrowserView);
      if(!allowed||!mounted)return;
      final ok=await launchUrl(uri,mode:internal?LaunchMode.inAppBrowserView:LaunchMode.externalApplication);
      if(ok)return;
    }catch(_){}
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Nie udało się otworzyć. Spróbuj w przeglądarce zewnętrznej.')));
  }
  Future<void> copy() async{
    if(!allowed||prompt.text.trim().isEmpty)return;
    await Clipboard.setData(ClipboardData(text:prompt.text));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Skopiowano. Wklej tekst samodzielnie u dostawcy.')));
  }
  @override Widget build(BuildContext c)=>!allowed?const Center(child:Text('Moduł AI ukryty w trybie prywatności.')):ListView(padding:const EdgeInsets.all(16),children:[
    Text('Wybierz asystenta',style:Theme.of(c).textTheme.titleLarge),
    const SizedBox(height:10),
    for(final e in aiProviders.entries)Card(child:RadioListTile<String>(value:e.key,groupValue:selected,title:Text(e.key),subtitle:Text(Uri.parse(e.value).host),onChanged:(v)async{if(v==null)return;setState(()=>selected=v);await m.store.setPref('ai_provider',v);})),
    SwitchListTile(title:const Text('Otwieraj w systemowym oknie przeglądarki'),subtitle:const Text('Na iOS/Android, jeśli obsługiwane. Logowanie i historia pozostają u dostawcy.'),value:inside,onChanged:(v)async{setState(()=>inside=v);await m.store.setPref('ai_in_app',v);}),
    FilledButton.icon(onPressed:()=>launch(),icon:const Icon(Icons.smart_toy_outlined),label:Text('Otwórz $selected')),
    OutlinedButton.icon(onPressed:()=>launch(external:true),icon:const Icon(Icons.open_in_new),label:const Text('Otwórz w zewnętrznej przeglądarce')),
    const Divider(height:32),
    Text('Przygotuj polecenie',style:Theme.of(c).textTheme.titleLarge),
    const SizedBox(height:8),
    Wrap(spacing:8,runSpacing:4,children:[for(final e in templates.entries)ActionChip(label:Text(e.key),onPressed:(){prompt.text=e.value;prompt.selection=TextSelection.collapsed(offset:prompt.text.length);})]),
    const SizedBox(height:8),
    TextField(controller:prompt,maxLines:7,maxLength:10000,decoration:const InputDecoration(hintText:'Wpisz własne polecenie…')),
    Row(children:[Expanded(child:OutlinedButton.icon(onPressed:copy,icon:const Icon(Icons.copy),label:const Text('Kopiuj'))),const SizedBox(width:8),TextButton(onPressed:prompt.clear,child:const Text('Wyczyść'))]),
    const Padding(padding:EdgeInsets.all(8),child:Text('Polecenie nie jest zapisywane ani wysyłane automatycznie. Przeglądarka i dostawca mogą zapamiętywać sesję, historię lub schowek. Używasz własnego konta i jego dostępnego planu; aplikacja nie używa płatnego API.'))
  ]);
}
