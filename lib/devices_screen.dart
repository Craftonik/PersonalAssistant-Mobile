import 'package:flutter/material.dart';
import 'device_registry.dart';
import 'model.dart';
import 'screens.dart' show confirm, message;
import 'protocol.dart' show stamp;

class DevicesPage extends StatefulWidget {
  final Model model;
  const DevicesPage({super.key,required this.model});
  @override State<DevicesPage> createState()=>_DevicesPageState();
}
class _DevicesPageState extends State<DevicesPage> {
  List<DeviceInfo> devices=[];
  String error='';
  bool busy=false,loaded=false;
  Model get m=>widget.model;
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_)=>refresh());}
  Future<void> refresh() async {
    if(!mounted||busy||m.locked||m.privacy)return;
    setState((){busy=true;error='';});
    try{
      final data=await m.sync.devices();
      if(mounted)setState((){devices=data;loaded=true;});
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> rename() async{
    final field=TextEditingController(text:m.sync.deviceName);
    final name=await showDialog<String>(context:context,builder:(c)=>AlertDialog(title:const Text('Nazwa tego urządzenia'),content:TextField(controller:field,maxLength:80,decoration:const InputDecoration(labelText:'Nazwa np. iPhone - prywatny')),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(c,field.text),child:const Text('Zapisz'))]));
    field.dispose();if(!mounted||name==null||m.locked||m.privacy)return;
    setState(()=>busy=true);
    try{await m.sync.renameDevice(name);}catch(e){if(mounted)message(context,e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
    await refresh();
  }
  Future<void> revoke(DeviceInfo device) async {
    if(!await confirm(context,'Odłączyć ${device.name}?','Urządzenie obsługujące rejestr zakończy synchronizację przy następnym sprawdzeniu. Nie usuwa to jego lokalnych danych ani nie zmienia wspólnego hasła Firebase.')||!mounted||m.locked||m.privacy)return;
    setState(()=>busy=true);
    try{await m.sync.revokeDevice(device.id);if(mounted)message(context,'Zlecono odłączenie urządzenia.');}
    catch(e){if(mounted)message(context,e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
    await refresh();
  }
  IconData icon(String platform)=>platform=='Windows'?Icons.computer:platform=='PWA'?Icons.language:Icons.smartphone;
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:m,builder:(c,_)=>Scaffold(
    appBar:AppBar(title:const Text('Moje urządzenia'),actions:[IconButton(onPressed:busy||m.sync.running||m.locked||m.privacy||!m.sync.connected?null:refresh,tooltip:'Odśwież urządzenia',icon:const Icon(Icons.refresh))]),
    body:m.locked||m.privacy?const Center(child:Text('Lista ukryta w trybie prywatności.')):!m.sync.connected?Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(m.sync.state,textAlign:TextAlign.center))):ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:ListTile(leading:const Icon(Icons.devices),title:Text(m.sync.deviceName),subtitle:Text('To urządzenie • ${m.sync.registryStatus}'),trailing:IconButton(onPressed:busy||m.sync.running?null:rename,icon:const Icon(Icons.edit_outlined),tooltip:'Zmień nazwę'))),
      if(busy)const LinearProgressIndicator(),
      if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(error,style:TextStyle(color:Theme.of(c).colorScheme.error))),
      if(loaded&&devices.isEmpty)const Text('Brak zarejestrowanych urządzeń.'),
      for(final d in devices)Card(child:ListTile(
        leading:Icon(icon(d.platform),color:d.revoked?Colors.grey:Theme.of(c).colorScheme.primary),
        title:Text(d.name+(d.id==m.sync.deviceId?' (to urządzenie)':'')),
        subtitle:Text('${d.platform} • ${d.version}\n${d.revoked?'Odłączone':d.recentlyActive?'Ostatnio aktywne':'Brak niedawnej aktywności'}\nOstatnia aktywność: ${stamp(d.lastSeen.toLocal())}'),
        isThreeLine:true,
        trailing:d.id==m.sync.deviceId||d.revoked?null:IconButton(tooltip:'Odłącz urządzenie',onPressed:busy||m.sync.running?null:()=>revoke(d),icon:const Icon(Icons.link_off))
      )),
      const Padding(padding:EdgeInsets.all(12),child:Text('Rejestr pokazuje przybliżony czas ostatniego połączenia, nie status online na żywo. Starsze wersje nie są widoczne. Odłączenie nie wycofuje uprawnień wspólnego konta Firebase; w razie utraty urządzenia zabezpiecz również konto.'))
    ])
  ));
}
