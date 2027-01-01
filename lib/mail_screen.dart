import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'device.dart';
import 'mail_imap.dart';
import 'mail_smtp.dart';
import 'mail_compose.dart';
import 'model.dart';

const _accountKey='mail_accounts_local_v1';
const _webmail={'Gmail':'https://mail.google.com','Outlook':'https://outlook.live.com','WP Poczta':'https://poczta.wp.pl','Onet Poczta':'https://poczta.onet.pl','Interia':'https://poczta.interia.pl'};

String _error(Object e){
  if(e is MailFailure)return e.message;
  if(e is HandshakeException)return 'Nie udało się potwierdzić certyfikatu TLS serwera.';
  if(e is SocketException||e is TimeoutException)return 'Brak połączenia z serwerem pocztowym. Organizer nadal działa offline.';
  return 'Operacja nie powiodła się. Sprawdź ustawienia i spróbuj ponownie.';
}
Future<void> _openWeb(BuildContext c,String url) async{
  try {
    if(await launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication))return;
  }catch(_){}
  if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Nie można otworzyć poczty.')));
}
class MailPanel extends StatefulWidget {
  final Model model;
  const MailPanel({super.key,required this.model});
  @override State<MailPanel> createState()=>_MailPanelState();
}
class _MailPanelState extends State<MailPanel>{
  List<MailAccount> accounts=[];
  MailAccount? account;
  MailSnapshot? snap;
  Set<int> checked={};
  String query='',error='';
  bool busy=false,loaded=false,loadFailed=false,unread=false,newest=true;
  int epoch=0;
  bool get hidden=>widget.model.locked||widget.model.privacy;
  bool get active=>mounted&&!hidden;
  @override void initState(){super.initState();widget.model.addListener(_security);unawaited(_load());}
  @override void dispose(){epoch++;widget.model.removeListener(_security);super.dispose();}
  void _security(){
    if(hidden&&mounted){epoch++;setState((){snap=null;checked={};query='';busy=false;error='';});}
  }
  Future<void> _load() async{
    try{
      final raw=await vault.read(key:_accountKey);
      final parsed=raw==null?<MailAccount>[]:(jsonDecode(raw) as List).map((e)=>MailAccount.fromJson(Map<String,dynamic>.from(e as Map))).toList();
      if(mounted)setState((){accounts=parsed;account=accounts.isEmpty?null:accounts.first;loaded=true;loadFailed=false;error='';});
      if(active&&account!=null)await _refresh('INBOX');
    }catch(_){if(mounted)setState((){loaded=true;loadFailed=true;error='Nie można otworzyć zabezpieczonego magazynu kont.';});}
  }
  Future<void> _save(List<MailAccount> list) async{
    await vault.write(key:_accountKey,value:jsonEncode(list.map((a)=>a.toJson()).toList()));
    if(mounted)setState(()=>accounts=list);
  }
  Future<T> _session<T>(MailAccount a,Future<T> Function(ImapSession) action) async{
    final s=await ImapSession.connect(a);
    try{return await action(s);}finally{await s.close();}
  }
  Future<void> _refresh([String? wire]) async{
    final a=account;
    if(!active||busy||a==null)return;
    final id=++epoch;
    final folder=wire??snap?.folder.wire??'INBOX';
    setState((){busy=true;error='';snap=null;checked={};});
    try{
      final data=await _session(a,(s)=>s.snapshot(folder));
      if(active&&id==epoch)setState(()=>snap=data);
    }catch(e){if(active&&id==epoch)setState(()=>error=_error(e));}
    finally{if(mounted&&id==epoch)setState(()=>busy=false);}
  }
  Future<void> _edit([MailAccount? initial]) async{
    final result=await showDialog<MailAccount>(context:context,builder:(_)=>_AccountDialog(initial:initial,model:widget.model));
    if(!active||result==null)return;
    if(accounts.any((a)=>a!=initial&&a.address.toLowerCase()==result.address.toLowerCase())){setState(()=>error='Konto z tym adresem już istnieje. Edytuj je z menu konta.');return;}
    final id=++epoch;
    final next=accounts.where((a)=>a!=initial).toList()..add(result);
    setState((){busy=true;error='';});
    try{
      // Check credentials over verified TLS before storing.
      await _session(result,(s)async{await s.folders();});
      if(!active||id!=epoch)return;
      if(result.smtpHost.isNotEmpty){final smtp=await SmtpSession.connect(result);await smtp.close();}
      if(!active||id!=epoch)return;
      await _save(next);
      if(!active||id!=epoch)return;
      setState((){account=result;snap=null;checked={};});
    }catch(e){if(active)setState(()=>error=_error(e));}
    finally{if(mounted)setState(()=>busy=false);}
    if(active&&id==epoch&&account==result)await _refresh('INBOX');
  }
  Future<void> _remove() async{
    final a=account;if(a==null)return;
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Odłącz konto?'),content:const Text('Usunie dane logowania z tego urządzenia. Nie usuwa skrzynki ani wiadomości u dostawcy.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Odłącz'))]));
    if(ok!=true||!active)return;
    setState(()=>busy=true);
    try{
      await _save(accounts.where((x)=>x!=a).toList());
      if(mounted)setState((){account=accounts.isEmpty?null:accounts.first;snap=null;checked={};error='';});
    }catch(e){if(active)setState(()=>error=_error(e));}
    finally{if(mounted)setState(()=>busy=false);}
    if(active&&account!=null&&account!=a)await _refresh('INBOX');
  }
  Future<void> _mutation(String action,{MailFolder? to}) async{
    final a=account,s=snap;
    final uids=Set<int>.from(checked);
    if(!active||busy||a==null||s==null||uids.isEmpty)return;
    if(to!=null){
      final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(to.trash?'Przenieść do kosza?':'Przenieść wiadomości?'),content:Text('${uids.length} wiadomości → ${to.name}. Zmiana pojawi się również u dostawcy poczty.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Anuluj')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Przenieś'))]));
      if(ok!=true||!active)return;
    }
    final id=++epoch;
    setState((){busy=true;error='';});
    var changed=false;
    try{
      await _session(a,(session)=>to==null?session.mark(s,uids,action=='read'):session.move(s,uids,to));
      changed=true;
    }catch(e){if(active&&epoch==id)setState(()=>error='${_error(e)} Odśwież skrzynkę przed ponowieniem.');}
    finally{if(mounted&&epoch==id)setState((){busy=false;checked={};if(!changed)snap=null;});}
    if(active&&epoch==id&&changed)await _refresh(s.folder.wire);
  }
  Future<void> _chooseFolder() async{
    final s=snap;if(s==null)return;
    final target=await showDialog<MailFolder>(context:context,builder:(c)=>SimpleDialog(title:const Text('Przenieś do folderu'),children:[for(final f in s.folders.where((f)=>f.wire!=s.folder.wire))SimpleDialogOption(onPressed:()=>Navigator.pop(c,f),child:Text(f.name))]));
    if(target!=null&&active)await _mutation('move',to:target);
  }
  Future<void> _body(MailHeader h) async{
    final a=account,s=snap;if(!active||busy||a==null||s==null)return;
    final id=++epoch;
    setState((){busy=true;error='';});
    MailBody? body;
    try{body=await _session(a,(session)=>session.body(s,h));}
    catch(e){if(active&&epoch==id)setState(()=>error=_error(e));}
    finally{if(mounted&&epoch==id)setState(()=>busy=false);}
    if(!active||epoch!=id||body==null)return;
    final message=body;
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>MailMessageView(model:widget.model,account:a,header:h,message:message)));
  }
  Future<void> _compose() async{
    final a=account;
    if(!active||busy||a==null)return;
    if(a.smtpHost.isEmpty){await _edit(a);return;}
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>MailCompose(model:widget.model,account:a)));
  }
  @override Widget build(BuildContext c){
    if(hidden)return const Center(child:Text('Poczta ukryta w trybie prywatności. Wyłącz go w ustawieniach, aby zobaczyć wiadomości.',textAlign:TextAlign.center));
    if(!loaded)return const Center(child:CircularProgressIndicator());
    final s=snap;
    final list=(s?.messages??<MailHeader>[]).where((h)=> (!unread||!h.seen)&&('${h.subject} ${h.sender} ${h.date}'.toLowerCase().contains(query.toLowerCase().trim()))).toList();
    if(!newest)list.sort((a,b)=>a.uid.compareTo(b.uid));
    MailFolder? trash;
    if(s!=null){for(final folder in s.folders){if(folder.trash&&folder.wire!=s.folder.wire){trash=folder;break;}}}
    final trashFolder=trash;
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,6,12,4),child:Column(children:[
        Row(children:[
          Expanded(child:DropdownButton<MailAccount>(isExpanded:true,value:account,hint:const Text('Wybierz konto'),items:[for(final a in accounts)DropdownMenuItem(value:a,child:Text(a.address,overflow:TextOverflow.ellipsis))],onChanged:busy||loadFailed?null:(a){setState((){account=a;snap=null;checked={};});unawaited(_refresh('INBOX'));})),
          IconButton(onPressed:busy||loadFailed?null:()=>_edit(),tooltip:'Dodaj konto',icon:const Icon(Icons.person_add_alt_1)),
          if(account!=null)PopupMenuButton<String>(enabled:!busy&&!loadFailed,onSelected:(v){if(v=='edit'){unawaited(_edit(account));}else{unawaited(_remove());}},itemBuilder:(_)=>const [
            PopupMenuItem(value:'edit',child:Text('Edytuj konto')),
            PopupMenuItem(value:'remove',child:Text('Odłącz konto'))
          ]),
          PopupMenuButton<String>(tooltip:'Poczta w przeglądarce',icon:const Icon(Icons.open_in_new),onSelected:(v)=>_openWeb(c,v),itemBuilder:(_)=>[for(final e in _webmail.entries)PopupMenuItem(value:e.value,child:Text(e.key))])
        ]),
        if(account!=null)SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:busy?null:_compose,icon:const Icon(Icons.edit_outlined),label:Text(account!.smtpHost.isEmpty?'Skonfiguruj wysyłanie':'Nowa wiadomość'))),
        if(s!=null)Row(children:[
          Expanded(child:DropdownButton<String>(isExpanded:true,value:s.folder.wire,items:[for(final f in s.folders)DropdownMenuItem(value:f.wire,child:Text(f.name,overflow:TextOverflow.ellipsis))],onChanged:busy?null:(v){if(v!=null)unawaited(_refresh(v));})),
          IconButton(onPressed:busy?null:()=>_refresh(),tooltip:'Odśwież',icon:const Icon(Icons.refresh))
        ]),
        if(account!=null&&s==null&&!busy)OutlinedButton.icon(onPressed:()=>_refresh(),icon:const Icon(Icons.refresh),label:const Text('Połącz z pocztą')),
        if(s!=null)...[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Szukaj w ostatnich 50 wiadomościach'),onChanged:(v)=>setState(()=>query=v)),
          Row(children:[FilterChip(label:const Text('Nieprzeczytane'),selected:unread,onSelected:(v)=>setState(()=>unread=v)),const Spacer(),IconButton(tooltip:newest?'Najpierw najnowsze':'Najpierw najstarsze',onPressed:()=>setState(()=>newest=!newest),icon:Icon(newest?Icons.arrow_downward:Icons.arrow_upward))]),
          if(checked.isNotEmpty)Wrap(spacing:3,children:[
            TextButton(onPressed:busy?null:()=>setState(()=>checked={}),child:Text('Zaznaczono: ${checked.length}')),
            IconButton(tooltip:'Oznacz przeczytane',onPressed:busy?null:()=>_mutation('read'),icon:const Icon(Icons.mark_email_read_outlined)),
            IconButton(tooltip:'Oznacz nieprzeczytane',onPressed:busy?null:()=>_mutation('unread'),icon:const Icon(Icons.mark_email_unread_outlined)),
            IconButton(tooltip:s.canMove?'Przenieś':'Serwer nie obsługuje UID MOVE',onPressed:busy||!s.canMove?null:_chooseFolder,icon:const Icon(Icons.folder_open)),
            IconButton(tooltip:'Do kosza',onPressed:busy||!s.canMove||trashFolder==null?null:()=>_mutation('move',to:trashFolder),icon:const Icon(Icons.delete_outline)),
          ])else Row(children:[Text('${list.length} wiadomości'),const Spacer(),TextButton(onPressed:busy||list.isEmpty?null:()=>setState(()=>checked=list.map((h)=>h.uid).toSet()),child:const Text('Zaznacz widoczne'))]),
        ],
        if(busy)const LinearProgressIndicator(),
        if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(8),child:Text(error,style:TextStyle(color:Theme.of(c).colorScheme.error))),
        if(loadFailed)TextButton(onPressed:_load,child:const Text('Ponów odczyt kont')),
      ])),
      Expanded(child:s==null?ListView(padding:const EdgeInsets.all(20),children:[
        if(account==null&&!loadFailed)...[
          const Icon(Icons.mail_outline,size:60),const SizedBox(height:16),const Text('Dodaj konto IMAP (TLS)',textAlign:TextAlign.center,style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          const SizedBox(height:8),const Text('Wymaga internetu i hasła aplikacji, jeśli dostawca je obsługuje. Dane logowania pozostają w bezpiecznym magazynie tego telefonu. Wiadomości nie są zapisywane lokalnie.'),
          const SizedBox(height:12),FilledButton(onPressed:busy?null:()=>_edit(),child:const Text('Dodaj konto')),
        ],
        const SizedBox(height:10),const Text('Poczta przez oficjalną stronę'),
        for(final e in _webmail.entries)ListTile(title:Text(e.key),trailing:const Icon(Icons.open_in_new),onTap:()=>_openWeb(c,e.value))
      ]):list.isEmpty?const Center(child:Text('Brak wiadomości w tym widoku.')):ListView.separated(itemCount:list.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(c,i){
        final h=list[i];
        return ListTile(leading:Checkbox(value:checked.contains(h.uid),onChanged:busy?null:(v)=>setState((){if(v==true){checked.add(h.uid);}else{checked.remove(h.uid);}})),
          title:Text(h.subject,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:h.seen?FontWeight.normal:FontWeight.bold)),
          subtitle:Text('${h.sender}\n${h.date}',maxLines:2,overflow:TextOverflow.ellipsis),
          trailing:Icon(h.seen?Icons.drafts_outlined:Icons.mark_email_unread_outlined),
          onTap:busy?null:()=>_body(h),onLongPress:busy?null:()=>setState(()=>checked.add(h.uid)));
      }))
    ]);
  }
}

class _AccountDialog extends StatefulWidget{
  final MailAccount? initial;final Model model;
  const _AccountDialog({required this.initial,required this.model});
  @override State<_AccountDialog> createState()=>_AccountDialogState();
}
class _AccountDialogState extends State<_AccountDialog>{
  late final TextEditingController address,host,port,password,smtpHost,smtpPort;
  String error='';
  bool consent=false;
  @override void initState(){super.initState();final a=widget.initial;
    address=TextEditingController(text:a?.address??'');host=TextEditingController(text:a?.host??'');port=TextEditingController(text:'${a?.port??993}');password=TextEditingController(text:a?.password??'');smtpHost=TextEditingController(text:a?.smtpHost??'');smtpPort=TextEditingController(text:'${a?.smtpPort??465}');}
  @override void dispose(){address.dispose();host.dispose();port.dispose();password.dispose();smtpHost.dispose();smtpPort.dispose();super.dispose();}
  void submit(){
    final a=MailAccount(address.text.trim(),host.text.trim(),int.tryParse(port.text)??0,password.text,smtpHost:smtpHost.text.trim(),smtpPort:int.tryParse(smtpPort.text)??465);
    try{a.validate();if(a.smtpHost.isNotEmpty&&!validMailbox(a.address))throw const MailFailure('Wysyłanie wymaga poprawnego adresu e-mail ASCII.');Navigator.pop(context,a);}catch(e){setState(()=>error=_error(e));}
  }
  @override Widget build(BuildContext c)=>AnimatedBuilder(animation:widget.model,builder:(c,_) {
    if(widget.model.locked||widget.model.privacy)return AlertDialog(title:const Text('Konto ukryte'),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Zamknij'))]);
    return AlertDialog(title:Text(widget.initial==null?'Dodaj konto IMAP':'Edytuj konto'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Text('Gmail: imap.gmail.com, port 993 i hasło aplikacji. Outlook/Microsoft 365: wybierz stronę dostawcy (OAuth jeszcze niedostępne). Inne konta: sprawdź ustawienia IMAP TLS u dostawcy.'),
      Wrap(spacing:8,children:[
        OutlinedButton(onPressed:(){setState((){host.text='imap.gmail.com';port.text='993';smtpHost.text='smtp.gmail.com';smtpPort.text='465';consent=false;});},child:const Text('Ustaw serwery Gmail')),
        TextButton(onPressed:()=>_openWeb(c,_webmail['Outlook']!),child:const Text('Otwórz Outlook'))
      ]),
      TextField(controller:address,keyboardType:TextInputType.emailAddress,autocorrect:false,decoration:const InputDecoration(labelText:'E-mail / login')),
      TextField(controller:host,keyboardType:TextInputType.url,autocorrect:false,decoration:const InputDecoration(labelText:'Serwer IMAP TLS',hintText:'imap.gmail.com')),
      TextField(controller:port,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Port (TLS)')),
      TextField(controller:password,obscureText:true,enableSuggestions:false,autocorrect:false,decoration:const InputDecoration(labelText:'Hasło aplikacji / IMAP')),
      const Divider(),
      const Text('Opcjonalna poczta wychodząca (SMTP). Wpisz tylko oficjalny serwer dostawcy z bezpośrednim TLS; nie używaj portu STARTTLS. Będą używane te same dane logowania. Gmail: smtp.gmail.com, port 465, jeśli konto dopuszcza hasło aplikacji.'),
      TextField(controller:smtpHost,keyboardType:TextInputType.url,autocorrect:false,decoration:const InputDecoration(labelText:'Serwer SMTP TLS (opcjonalny)',hintText:'smtp.gmail.com')),
      TextField(controller:smtpPort,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Port SMTP (bezpośredni TLS)')),
      CheckboxListTile(contentPadding:EdgeInsets.zero,value:consent,onChanged:(v)=>setState(()=>consent=v??false),title:const Text('Zgadzam się na logowanie do wskazanych serwerów IMAP i SMTP (jeśli ustawiony) oraz zapis danych w zabezpieczonym magazynie tego urządzenia.')),
      if(error.isNotEmpty)Text(error,style:TextStyle(color:Theme.of(c).colorScheme.error))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Anuluj')),FilledButton(onPressed:consent?submit:null,child:const Text('Połącz i zapisz'))]);
  });
}
