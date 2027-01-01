import 'dart:io';
import 'package:flutter/material.dart';
import 'model.dart';
import 'runtime_policy.dart';

class WidgetCards extends StatelessWidget{
  final Model model;
  const WidgetCards({super.key,required this.model});
  @override Widget build(BuildContext c){
    final cards=model.widgetData();
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      for(final key in model.widgetKinds)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(cards[key]?['title']?.toString()??widgetNames[key]!,style:Theme.of(c).textTheme.titleMedium),
        Text(cards[key]?['subtitle']?.toString()??'',style:Theme.of(c).textTheme.bodySmall),
        for(final line in (cards[key]?['lines'] as List? ?? []))Padding(padding:const EdgeInsets.only(top:4),child:Text(line.toString(),maxLines:2,overflow:TextOverflow.ellipsis))
      ]))),
      if(model.widgetKinds.isEmpty)const Text('Nie wybrano widżetów.')
    ]);
  }
}
class WidgetSettingsPage extends StatelessWidget{
  final Model model;
  const WidgetSettingsPage({super.key,required this.model});
  @override Widget build(BuildContext c)=>AnimatedBuilder(animation:model,builder:(c,_)=>Scaffold(
    appBar:AppBar(title:const Text('Widżety')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:SwitchListTile(title:const Text('Pokaż na pulpicie aplikacji'),subtitle:const Text('Działa także na iPhonie.'),value:model.dashboardWidgets,onChanged:(v)async{model.dashboardWidgets=v;await model.change('dashboard_widgets',v);})),
      Card(child:SwitchListTile(title:const Text('Ukryj dane w widżetach'),subtitle:const Text('Blokada PIN / biometria i tryb prywatności zawsze ukrywają dane.'),value:model.widgetPrivate,onChanged:(v)async{model.widgetPrivate=v;await model.change('widget_private',v);})),
      Text('Zawartość',style:Theme.of(c).textTheme.titleLarge),
      for(final e in widgetNames.entries)CheckboxListTile(title:Text(e.value),value:model.widgetKinds.contains(e.key),onChanged:(v)async{
        final next=model.widgetKinds.toSet();if(v==true){next.add(e.key);}else{next.remove(e.key);}
        model.widgetKinds=widgetNames.keys.where(next.contains).toList();await model.change('widget_kinds',model.widgetKinds);
      }),
      DropdownButtonFormField<int>(value:model.widgetRows,decoration:const InputDecoration(labelText:'Maksymalna liczba wierszy'),items:const [DropdownMenuItem(value:2,child:Text('2 — kompaktowo')),DropdownMenuItem(value:4,child:Text('4 — szczegółowo'))],onChanged:(v)async{if(v!=null){model.widgetRows=v;await model.change('widget_rows',v);}}),
      const SizedBox(height:16),Text('Podgląd',style:Theme.of(c).textTheme.titleLarge),
      WidgetCards(model:model),
      if(Platform.isAndroid)...[
        const Text('Aby dodać widżet systemowy, przytrzymaj wolne miejsce na ekranie głównym telefonu. Wyłączenie pozycji tutaj ukrywa jej treść, nie usuwa istniejącego widżetu z ekranu.'),
        OutlinedButton.icon(onPressed:()=>model.publishNative(force:true),icon:const Icon(Icons.refresh),label:const Text('Odśwież widżety telefonu'))
      ]else const Text('W darmowym wariancie iOS widżety są dostępne wewnątrz aplikacji, nie na ekranie głównym systemu.')
    ])
  ));
}
