import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'mail_imap.dart';
import 'mail_smtp.dart';
import 'model.dart';

String mailUiError(Object e){
  if(e is MailFailure)return e.message;
  if(e is HandshakeException)return 'Nie udało się potwierdzić certyfikatu TLS serwera.';
  if(e is SocketException||e is TimeoutException)return 'Brak połączenia z serwerem pocztowym.';
  return 'Operacja nie powiodła się. Sprawdź ustawienia.';
}
String mailSize(int n)=>n<1024?'$n B':n<1024*1024?'${(n/1024).toStringAsFixed(1)} KiB':'${(n/(1024*1024)).toStringAsFixed(1)} MiB';

/// Mail drafts exist only in memory. A privacy/lock transition permanently
/// invalidates an open editor and closes any active SMTP session.
class MailCompose extends StatefulWidget{
  final Model model;
  final MailAccount account;
  final String to,subject,text,title;
  final String? replyId;
  const MailCompose({super.key,required this.model,required this.account,this.to='',this.subject='',this.text='',this.title='Nowa wiadomość',this.replyId});
  @override State<MailCompose> createState()=>_MailComposeState();
}
class _MailComposeState extends State<MailCompose>{
  late final TextEditingController to,cc,bcc,subject,body;
  final attachments=<MailAttachment>[];
  bool busy=false,invalidated=false,uncertain=false,showCopies=false,sent=false;
  String status='';
  SmtpSession? session;
  bool get allowed=>mounted&&!invalidated&&!widget.model.locked&&!widget.model.privacy;
  @override void initState(){
    super.initState();
    to=TextEditingController(text:widget.to);cc=TextEditingController();bcc=TextEditingController();
    subject=TextEditingController(text:widget.subject);body=TextEditingController(text:widget.text);
    widget.model.addListener(_security);
  }
  void _security(){
    if(!mounted||invalidated||(!widget.model.locked&&!widget.model.privacy))return;
    invalidated=true;
    final s=session;if(s!=null)unawaited(s.close());
    to.clear();cc.clear();bcc.clear();subject.clear();body.clear();attachments.clear();
    setState((){status='Szkic odrzucony z powodu blokady lub trybu prywatności. Jeśli trwało wysyłanie, sprawdź pocztę dostawcy przed ponowieniem.';});
  }
  @override void dispose(){
    invalidated=true;widget.model.removeListener(_security);
    final s=session;if(s!=null)unawaited(s.close());
    to.dispose();cc.dispose();bcc.dispose();subject.dispose();body.dispose();attachments.clear();super.dispose();
  }
  Future<void> _add() async{
    if(!allowed||busy||uncertain||sent)return;
    setState(()=>busy=true);
    try{
      final result=await FilePicker.platform.pickFiles(type:FileType.any,allowMultiple:true,withData:false,withReadStream:true);
      if(result==null||!allowed)return;
      final added=<MailAttachment>[];
      var total=attachments.fold<int>(0,(n,a)=>n+a.bytes.length);
      if(attachments.length+result.files.length>maxOutgoingAttachments)throw const MailFailure('Maksymalnie 10 załączników.');
      for(final f in result.files){
        if(!allowed)return;
        if(f.size<0||f.size>maxAttachmentBytes-total)throw const MailFailure('Załączniki mogą mieć razem do 8 MiB.');
        final stream=f.readStream??(f.path==null?null:File(f.path!).openRead());
        if(stream==null)throw const MailFailure('Nie można odczytać tego pliku.');
        final buffer=BytesBuilder(copy:false);
        await for(final chunk in stream.timeout(const Duration(seconds:20))){
          if(!allowed)return;
          if(buffer.length+chunk.length>maxAttachmentBytes-total)throw const MailFailure('Przekroczono limit rozmiaru załączników.');
          buffer.add(chunk);
        }
        final data=buffer.takeBytes();
        total+=data.length;added.add(MailAttachment(safeAttachmentName(f.name),data));
      }
      if(allowed)setState((){attachments.addAll(added);status='';});
    }catch(e){if(allowed)setState(()=>status=mailUiError(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _send() async{
    if(!allowed||busy||uncertain||sent)return;
    MailDraft draft;
    try{
      draft=MailDraft(to:parseRecipients(to.text),cc:parseRecipients(cc.text),bcc:parseRecipients(bcc.text),subject:subject.text,text:body.text,attachments:List.of(attachments),replyId:widget.replyId);
      draft.validate(widget.account.address);
    }catch(e){setState(()=>status=mailUiError(e));return;}
    setState(()=>busy=true);
    try{
      final confirmed=await showDialog<bool>(context:context,builder:(c)=>AnimatedBuilder(animation:widget.model,builder:(c,_){
        if(!allowed)return AlertDialog(title:const Text('Wysyłanie anulowane'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Zamknij'))]);
        return AlertDialog(title:const Text('Wysłać wiadomość?'),content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
          Text('Od: ${widget.account.address}'),
          Text('Do: ${draft.to.join(', ')}'),
          if(draft.cc.isNotEmpty)Text('DW: ${draft.cc.join(', ')}'),
          if(draft.bcc.isNotEmpty)Text('UDW: ${draft.bcc.join(', ')}'),
          const Divider(),Text(draft.subject.isEmpty?'(bez tematu)':draft.subject),
          for(final a in draft.attachments)Text('${a.name} · ${mailSize(a.bytes.length)}'),
          const SizedBox(height:8),const Text('Wiadomość zostanie przekazana serwerowi pocztowemu. Nie można jej cofnąć po przyjęciu przez serwer.')
        ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Wróć')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Wyślij teraz'))]);
      }));
      if(confirmed!=true||!allowed)return;
      setState(()=>status='Łączenie z serwerem SMTP…');
      final s=await SmtpSession.connect(widget.account);
      session=s;
      try{
        if(!allowed)return;
        setState(()=>status='Wysyłanie…');
        await s.send(widget.account,draft,permitted:()=>allowed&&!uncertain);
        if(allowed){
          to.clear();cc.clear();bcc.clear();subject.clear();body.clear();attachments.clear();
          setState((){sent=true;status='Serwer SMTP przyjął wiadomość. Dostarczenie i zapis w folderze Wysłane zależą od dostawcy.';});
        }
      }finally{session=null;await s.close();}
    }on SmtpUncertain catch(e){if(allowed)setState((){uncertain=true;status=e.message;});}
    catch(e){if(allowed)setState(()=>status=mailUiError(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final enabled=!busy&&!uncertain&&!sent;
    return PopScope(canPop:!busy||invalidated,child:Scaffold(
      appBar:AppBar(title:Text(widget.title),actions:[if(allowed&&!sent&&!uncertain)IconButton(icon:const Icon(Icons.send_outlined),tooltip:'Wyślij',onPressed:enabled?_send:null)]),
      body:!allowed?Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(status.isEmpty?'Szkic niedostępny.':status,textAlign:TextAlign.center))):
      sent?Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.check_circle_outline,size:48),const SizedBox(height:12),Text(status,textAlign:TextAlign.center),const SizedBox(height:12),FilledButton(onPressed:()=>Navigator.pop(context),child:const Text('Zamknij'))]))):
      ListView(padding:const EdgeInsets.all(16),children:[
        Text('Od: ${widget.account.address}',style:Theme.of(context).textTheme.labelLarge),
        TextField(controller:to,enabled:enabled,keyboardType:TextInputType.emailAddress,autocorrect:false,decoration:const InputDecoration(labelText:'Do',hintText:'adres@example.com, drugi@example.com')),
        TextButton(onPressed:enabled?()=>setState(()=>showCopies=!showCopies):null,child:Text(showCopies?'Ukryj DW / UDW':'Dodaj DW / UDW')),
        if(showCopies||cc.text.isNotEmpty||bcc.text.isNotEmpty)...[
          TextField(controller:cc,enabled:enabled,keyboardType:TextInputType.emailAddress,autocorrect:false,decoration:const InputDecoration(labelText:'DW (kopia)')),
          TextField(controller:bcc,enabled:enabled,keyboardType:TextInputType.emailAddress,autocorrect:false,decoration:const InputDecoration(labelText:'UDW (ukryta kopia)'))
        ],
        TextField(controller:subject,enabled:enabled,maxLength:500,decoration:const InputDecoration(labelText:'Temat')),
        TextField(controller:body,enabled:enabled,minLines:7,maxLines:20,keyboardType:TextInputType.multiline,decoration:const InputDecoration(hintText:'Napisz wiadomość',border:OutlineInputBorder())),
        const SizedBox(height:12),
        OutlinedButton.icon(onPressed:enabled?_add:null,icon:const Icon(Icons.attach_file),label:const Text('Dodaj załączniki')),
        Text('${attachments.length}/10 plików · ${mailSize(attachments.fold<int>(0,(n,a)=>n+a.bytes.length))} / 8 MiB'),
        for(var i=0;i<attachments.length;i++)ListTile(leading:const Icon(Icons.insert_drive_file_outlined),title:Text(attachments[i].name),subtitle:Text(mailSize(attachments[i].bytes.length)),trailing:IconButton(tooltip:'Usuń z wiadomości',onPressed:enabled?(){setState(()=>attachments.removeAt(i));}:null,icon:const Icon(Icons.close))),
        if(busy)const LinearProgressIndicator(),
        if(status.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(status)),
        if(uncertain)OutlinedButton(onPressed:()=>Navigator.pop(context),child:const Text('Zamknij i sprawdź pocztę dostawcy'))else FilledButton.icon(onPressed:enabled?_send:null,icon:const Icon(Icons.send),label:const Text('Sprawdź i wyślij')),
        const SizedBox(height:8),const Text('Szkic i załączniki nie są zapisywane ani synchronizowane. Wyjście z edytora odrzuca szkic.',style:TextStyle(fontSize:12))
      ])
    ));
  }
}

class MailMessageView extends StatefulWidget{
  final Model model;
  final MailAccount account;
  final MailHeader header;
  final MailBody message;
  const MailMessageView({super.key,required this.model,required this.account,required this.header,required this.message});
  @override State<MailMessageView> createState()=>_MailMessageViewState();
}
class _MailMessageViewState extends State<MailMessageView>{
  bool invalidated=false,exporting=false;
  bool get allowed=>mounted&&!invalidated&&!widget.model.locked&&!widget.model.privacy;
  @override void initState(){super.initState();widget.model.addListener(_security);}
  @override void dispose(){widget.model.removeListener(_security);super.dispose();}
  void _security(){if(mounted&&!invalidated&&(widget.model.locked||widget.model.privacy))setState(()=>invalidated=true);}
  Future<void> _save(MailAttachment a)async{
    if(!allowed||exporting)return;
    setState(()=>exporting=true);
    try{
      final confirmed=await showDialog<bool>(context:context,builder:(c)=>AnimatedBuilder(animation:widget.model,builder:(c,_)=>AlertDialog(title:Text(allowed?'Zapisać załącznik?':'Podgląd zablokowany'),content:allowed?Text('${a.name}\n${mailSize(a.bytes.length)}\nPlik zostanie zapisany poza prywatnym magazynem aplikacji. Nie otwieraj nieznanych plików.'):null,actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Anuluj')),if(allowed)FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Wybierz miejsce'))])));
      if(confirmed!=true||!allowed)return;
      final path=await FilePicker.platform.saveFile(dialogTitle:'Zapisz załącznik',fileName:safeAttachmentName(a.name),bytes:a.bytes);
      if(allowed&&path!=null)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Załącznik zapisany.')));
    }catch(e){if(allowed)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(mailUiError(e))));}
    finally{if(mounted)setState(()=>exporting=false);}
  }
  Future<void> _compose(bool forward) async{
    if(!allowed||widget.account.smtpHost.isEmpty)return;
    final h=widget.header,b=widget.message;
    final subject=forward?(h.subject.toLowerCase().startsWith('fwd:')?h.subject:'Fwd: ${h.subject}'):(h.subject.toLowerCase().startsWith('re:')?h.subject:'Re: ${h.subject}');
    final quote=b.text.length>40000?'${b.text.substring(0,40000)}\n[skrócono cytat]':b.text;
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>MailCompose(model:widget.model,account:widget.account,title:forward?'Przekaż dalej':'Odpowiedz',to:forward?'':b.replyTo,subject:subject.replaceAll(RegExp(r'[\r\n\x00-\x1f]'),' '),text:'\n\n--- Oryginalna wiadomość ---\nOd: ${h.sender}\nData: ${h.date}\n$quote',replyId:forward?null:b.messageId)));
  }
  @override Widget build(BuildContext c){
    final h=widget.header,b=widget.message;
    return Scaffold(appBar:AppBar(title:const Text('Wiadomość')),body:!allowed?const Center(child:Text('Podgląd zablokowany. Otwórz wiadomość ponownie.')):ListView(padding:const EdgeInsets.all(18),children:[
      Text(h.subject,style:Theme.of(c).textTheme.headlineSmall),const SizedBox(height:12),SelectableText(h.sender),Text(h.date),const Divider(),
      Wrap(spacing:8,runSpacing:8,children:[
        OutlinedButton.icon(onPressed:widget.account.smtpHost.isEmpty?null:()=>_compose(false),icon:const Icon(Icons.reply),label:const Text('Odpowiedz')),
        OutlinedButton.icon(onPressed:widget.account.smtpHost.isEmpty?null:()=>_compose(true),icon:const Icon(Icons.forward),label:const Text('Przekaż'))
      ]),
      if(widget.account.smtpHost.isEmpty)const Text('Aby odpowiadać, skonfiguruj SMTP w menu konta.'),
      const SizedBox(height:8),const Text('Bezpieczny podgląd tekstowy · obrazy zewnętrzne zablokowane',style:TextStyle(fontSize:12)),
      const SizedBox(height:12),SelectableText(b.text),const SizedBox(height:24),
      if(b.attachments.isNotEmpty)...[
        Text('Załączniki (${b.attachments.length})',style:Theme.of(c).textTheme.titleMedium),
        for(final a in b.attachments)ListTile(leading:const Icon(Icons.insert_drive_file_outlined),title:Text(a.name),subtitle:Text(mailSize(a.bytes.length)),trailing:IconButton(tooltip:'Zapisz plik',onPressed:exporting?null:()=>_save(a),icon:const Icon(Icons.download_outlined))),
        const Text('Przekazanie wiadomości nie dołącza plików automatycznie. Możesz je zapisać i dodać ręcznie.')
      ]
    ]));
  }
}
