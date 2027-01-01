import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:enough_mail/enough_mail.dart';
import 'package:html/parser.dart' as html;

class MailFailure implements Exception {
  final String message;
  const MailFailure(this.message);
  @override String toString()=>message;
}

String imapQuote(String value) {
  if(value.isEmpty||value.codeUnits.any((c)=>c<32||c>126)) {
    throw const MailFailure('Login, hasło aplikacji i nazwa folderu muszą mieć obsługiwany format ASCII.');
  }
  return '"${value.replaceAll('\\','\\\\').replaceAll('"','\\"')}"';
}

class MailAccount {
  final String address, host, password, smtpHost;
  final int port, smtpPort;
  const MailAccount(this.address,this.host,this.port,this.password,{this.smtpHost='',this.smtpPort=465});
  factory MailAccount.fromJson(Map<String,dynamic> j)=>MailAccount(j['address'] as String,j['host'] as String,j['port'] as int,j['password'] as String,smtpHost:j['smtpHost'] as String? ?? '',smtpPort:j['smtpPort'] as int? ?? 465);
  Map<String,dynamic> toJson()=>{'address':address,'host':host,'port':port,'password':password,'smtpHost':smtpHost,'smtpPort':smtpPort};
  void validate(){
    if(!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)||address.length>254||
       !RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9.\-]*[A-Za-z0-9])?$').hasMatch(host)||host.length>253||
       port<1||port>65535||password.length>512) {
      throw const MailFailure('Sprawdź adres e-mail, nazwę serwera i port TLS.');
    }
    imapQuote(address);imapQuote(password);
    if(smtpHost.isNotEmpty&&(!RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9.\-]*[A-Za-z0-9])?$').hasMatch(smtpHost)||smtpHost.length>253||smtpPort<1||smtpPort>65535))throw const MailFailure('Sprawdź serwer SMTP z bezpośrednim TLS.');
  }
}

class ImapFrame {
  final String control;
  final List<Uint8List> literals;
  const ImapFrame(this.control,this.literals);
}

/// Parses CRLF lines and IMAP literals without interpreting message contents as commands.
class ImapReader {
  final StreamIterator<List<int>> _source;
  List<int> _chunk=const [];
  int _position=0;
  static const timeout=Duration(seconds:20);
  ImapReader(Stream<List<int>> stream):_source=StreamIterator(stream);
  Future<void> _ensure() async {
    while(_position>=_chunk.length) {
      if(!await _source.moveNext().timeout(timeout))throw const MailFailure('Serwer zamknął połączenie.');
      _chunk=_source.current;_position=0;
    }
  }
  Future<Uint8List> _read(int count) async {
    final b=BytesBuilder(copy:false);
    while(count>0){
      await _ensure();
      final remaining=_chunk.length-_position;
      final n=count<remaining?count:remaining;
      b.add(_chunk.sublist(_position,_position+n));_position+=n;count-=n;
    }
    return b.takeBytes();
  }
  Future<String> _line() async {
    final b=BytesBuilder(copy:false);
    while(true){
      await _ensure();
      final end=_chunk.indexOf(10,_position);
      final next=end<0?_chunk.length:end+1;
      b.add(_chunk.sublist(_position,next));_position=next;
      if(b.length>65536)throw const MailFailure('Zbyt długa odpowiedź serwera.');
      if(end>=0)break;
    }
    final data=b.takeBytes();
    if(data.length<2||data[data.length-2]!=13)throw const MailFailure('Nieprawidłowa odpowiedź IMAP.');
    return latin1.decode(data.sublist(0,data.length-2));
  }
  Future<ImapFrame> frame({int maxBytes=8*1024*1024}) async {
    final lines=<String>[],literals=<Uint8List>[];
    var remaining=maxBytes;
    while(true){
      final line=await _line();
      lines.add(line);remaining-=line.length;
      final m=RegExp(r'\{(\d+)\+?\}$').firstMatch(line);
      if(remaining<0||lines.length>100)throw const MailFailure('Zbyt duża odpowiedź serwera.');
      if(m==null)break;
      final n=int.tryParse(m.group(1)!);
      if(n==null||n>remaining)throw const MailFailure('Wiadomość przekracza limit pobierania.');
      literals.add(await _read(n));remaining-=n;
    }
    return ImapFrame(lines.join(' '),literals);
  }
  Future<void> close()=>_source.cancel();
}

class MailFolder {
  final String wire, name;
  final bool trash;
  const MailFolder(this.wire,this.name,{this.trash=false});
}
String mailboxName(String wire) {
  // IMAP's default mailbox encoding is modified UTF-7.
  return wire.replaceAllMapped(RegExp(r'&([^-]*)-'),(m){
    final body=m.group(1)!;
    if(body.isEmpty)return '&';
    try {
      final bytes=base64.decode(base64.normalize(body.replaceAll(',','/')));
      if(bytes.length.isOdd)return m.group(0)!;
      return String.fromCharCodes([for(var i=0;i<bytes.length;i+=2)(bytes[i]<<8)|bytes[i+1]]);
    }catch(_){return m.group(0)!;}
  });
}

class MailHeader {
  final int uid, size;
  final String subject,sender,date;
  final bool seen;
  const MailHeader(this.uid,this.size,this.subject,this.sender,this.date,this.seen);
  factory MailHeader.fromFrame(ImapFrame f){
    int? number(String key)=>int.tryParse(RegExp(r'(?:^|[ (])'+key+r' (\d+)(?:[ )]|$)',caseSensitive:false).firstMatch(f.control)?.group(1)??'');
    final uid=number('UID'),size=number('RFC822.SIZE');
    if(uid==null||uid<1||size==null||f.literals.length!=1)throw const MailFailure('Brak identyfikatora lub nagłówka wiadomości.');
    final flags=RegExp(r'\bFLAGS \(([^)]*)\)',caseSensitive:false).firstMatch(f.control)?.group(1)??'';
    String subject='(bez tematu)',sender='Nieznany nadawca',date='';
    try{
      final mime=MimeMessage.parseFromData(f.literals.single);
      subject=mime.decodeSubject()??subject;
      sender=mime.decodeHeaderValue('From')??sender;
      date=mime.decodeHeaderValue('Date')??'';
    }catch(_){/* keep valid UID and show undecodable header safely */}
    String short(String s)=>s.length>1000?s.substring(0,1000):s;
    return MailHeader(uid,size,short(subject),short(sender),short(date),flags.toLowerCase().split(' ').contains(r'\seen'));
  }
}

class MailSnapshot {
  final List<MailFolder> folders;
  final MailFolder folder;
  final int validity;
  final List<MailHeader> messages;
  final bool canMove;
  const MailSnapshot(this.folders,this.folder,this.validity,this.messages,this.canMove);
}
class MailAttachment{
  final String name;
  final Uint8List bytes;
  const MailAttachment(this.name,this.bytes);
}
class MailBody {
  final String text, replyTo;
  final String? messageId;
  final List<MailAttachment> attachments;
  const MailBody(this.text,{this.replyTo='',this.messageId,this.attachments=const []});
  factory MailBody.fromBytes(Uint8List bytes){
    final mime=MimeMessage.parseFromData(bytes);
    var content=mime.decodeTextPlainPart();
    if(content==null){
      final raw=mime.decodeTextHtmlPart();
      if(raw!=null){
        final doc=html.parse(raw);
        for(final n in doc.querySelectorAll('script,style,template,head,noscript')){n.remove();}
        content=doc.body?.text;
      }
    }
    final result=content??'Nie udało się odczytać treści tekstowej. Otwórz wiadomość w poczcie dostawcy.';
    final recipients=mime.replyTo??mime.from??[];
    final attachments=<MailAttachment>[];
    var total=0;
    void collect(MimePart part,int depth){
      if(depth>32||attachments.length>=30)return;
      final children=part.parts;
      if(children!=null&&children.isNotEmpty){
        for(final child in children){collect(child,depth+1);}
        return;
      }
      try{
        final fileName=part.decodeFileName();
        final disposition=part.getHeaderValue('Content-Disposition')??'';
        if(fileName==null&&!disposition.toLowerCase().trimLeft().startsWith('attachment'))return;
        final data=part.decodeContentBinary();
        if(data==null||total+data.length>5*1024*1024)return;
        total+=data.length;
        final name=(fileName??'zalacznik-${attachments.length+1}').replaceAll(RegExp(r'[\x00-\x1f\x7f]'),'');
        attachments.add(MailAttachment(name.length>180?name.substring(0,180):name,data));
      }catch(_){/* malformed attachment; keep remaining message readable */}
    }
    collect(mime,0);
    return MailBody(result.length>250000?'${result.substring(0,250000)}\n\n[skrócono podgląd]':result,
      replyTo:recipients.map((a)=>a.email).join(', '),messageId:mime.getHeaderValue('Message-ID'),attachments:attachments);
  }
}

class ImapSession {
  final SecureSocket _socket;
  final ImapReader _reader;
  int _tag=0;
  Set<String> capabilities={};
  ImapSession._(this._socket):_reader=ImapReader(_socket);
  static Future<ImapSession> connect(MailAccount a) async {
    a.validate();
    final socket=await SecureSocket.connect(a.host,a.port,timeout:const Duration(seconds:15));
    final session=ImapSession._(socket);
    try {
      final greeting=await session._reader.frame().timeout(const Duration(seconds:25));
      if(!greeting.control.toUpperCase().startsWith('* OK '))throw const MailFailure('Serwer nie udostępnia obsługiwanego połączenia IMAP.');
      await session.command('LOGIN ${imapQuote(a.address)} ${imapQuote(a.password)}',login:true);
      final caps=await session.command('CAPABILITY');
      session.capabilities={
        for(final f in caps.where((f)=>f.control.toUpperCase().startsWith('* CAPABILITY ')))
          ...f.control.toUpperCase().substring(13).trim().split(RegExp(r'\s+'))
      };
      return session;
    } catch(_){await session.close();rethrow;}
  }
  Future<List<ImapFrame>> command(String command,{bool login=false}) async {
    final tag='A${++_tag}';
    return (() async{
      _socket.add(ascii.encode('$tag $command\r\n'));
      await _socket.flush();
      final result=<ImapFrame>[];
      var remaining=12*1024*1024;
      while(result.length<4000){
        final f=await _reader.frame(maxBytes:remaining);
        remaining-=f.control.length+f.literals.fold<int>(0,(n,b)=>n+b.length);
        if(f.control.startsWith('$tag ')){
          if(!RegExp('^'+tag+r' OK(?: |$)',caseSensitive:false).hasMatch(f.control))throw MailFailure(login?'Logowanie odrzucone. Użyj hasła aplikacji i sprawdź ustawienia IMAP.':'Serwer odrzucił operację IMAP.');
          return result;
        }
        if(!f.control.startsWith('* ' )||f.control.toUpperCase().startsWith('* BYE'))throw const MailFailure('Nieoczekiwana odpowiedź serwera.');
        result.add(f);
      }
      throw const MailFailure('Przekroczono limit odpowiedzi IMAP.');
    })().timeout(const Duration(seconds:45),onTimeout:(){_socket.destroy();throw const MailFailure('Przekroczono czas połączenia z pocztą.');});
  }
  Future<void> close() async {_socket.destroy();await _reader.close();}
  Future<List<MailFolder>> folders() async{
    final result=<MailFolder>[];
    for(final f in await command('LIST "" "*"')){
      final m=RegExp(r'^\* LIST \(([^)]*)\) (?:NIL|"(?:\\.|[^"\\])*") (.+)$',caseSensitive:false).firstMatch(f.control);
      if(m==null)continue;
      final flags=m.group(1)!.toLowerCase().split(' ');
      if(flags.contains(r'\noselect')||flags.contains(r'\nonexistent'))continue;
      var wire=m.group(2)!;
      if(wire.startsWith('"')&&wire.endsWith('"')){
        wire=wire.substring(1,wire.length-1).replaceAllMapped(RegExp(r'\\([\\"])'),(m)=>m.group(1)!);
      }else if(RegExp(r'^\{\d+\+?\}$').hasMatch(wire.trim())&&f.literals.length==1){wire=latin1.decode(f.literals.single);}
      try{imapQuote(wire);}catch(_){continue;}
      if(wire.toUpperCase()=='INBOX')wire='INBOX';
      if(result.any((x)=>x.wire==wire))continue;
      result.add(MailFolder(wire,wire=='INBOX'?'Odebrane':mailboxName(wire),trash:flags.contains(r'\trash')));
    }
    if(!result.any((x)=>x.wire=='INBOX'))result.insert(0,const MailFolder('INBOX','Odebrane'));
    result.sort((a,b)=>a.wire=='INBOX'?(b.wire=='INBOX'?0:-1):b.wire=='INBOX'?1:a.name.compareTo(b.name));
    return result;
  }
  Future<({int validity,int count})> select(MailFolder f,{bool write=false}) async {
    final rows=await command('${write?'SELECT':'EXAMINE'} ${imapQuote(f.wire)}');
    int? validity;int count=0;
    for(final row in rows){
      final a=RegExp(r'\[UIDVALIDITY (\d+)\]',caseSensitive:false).firstMatch(row.control);
      final b=RegExp(r'^\* (\d+) EXISTS$',caseSensitive:false).firstMatch(row.control);
      if(a!=null)validity=int.tryParse(a.group(1)!);
      if(b!=null)count=int.tryParse(b.group(1)!)??0;
    }
    if(validity==null||validity<1)throw const MailFailure('Nie udało się potwierdzić identyfikatora folderu.');
    return (validity:validity,count:count);
  }
  static bool isFetch(ImapFrame f)=>RegExp(r'^\* \d+ FETCH \(',caseSensitive:false).hasMatch(f.control);
  Future<MailSnapshot> snapshot(String wire) async{
    final fs=await folders();
    final found=fs.where((f)=>f.wire==wire);
    if(found.isEmpty)throw const MailFailure('Folder jest niedostępny.');
    final f=found.first,sel=await select(f);
    final list=<MailHeader>[];
    if(sel.count>0){
      final start=sel.count>50?sel.count-49:1;
      for(final row in await command('FETCH $start:${sel.count} (UID FLAGS RFC822.SIZE BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)])')){
        // Unsolicited FETCH flag updates have no header literal.
        if(isFetch(row)&&row.literals.isNotEmpty)list.add(MailHeader.fromFrame(row));
      }
    }
    list.sort((a,b)=>b.uid.compareTo(a.uid));
    return MailSnapshot(fs,f,sel.validity,list,capabilities.contains('MOVE'));
  }
  Future<void> verify(MailSnapshot snap,{bool write=false}) async {
    final current=await select(snap.folder,write:write);
    if(current.validity!=snap.validity)throw const MailFailure('Folder został zmieniony na serwerze. Odśwież listę.');
  }
  static bool forUid(ImapFrame f,int uid)=>isFetch(f)&&RegExp(r'(?:^|[ (])UID '+uid.toString()+r'(?:[ )]|$)',caseSensitive:false).hasMatch(f.control);
  Future<MailBody> body(MailSnapshot snap,MailHeader header) async {
    await verify(snap);
    final sizeRows=await command('UID FETCH ${header.uid} (UID RFC822.SIZE)');
    int? size;
    for(final f in sizeRows.where((f)=>forUid(f,header.uid))){
      size=int.tryParse(RegExp(r'\bRFC822\.SIZE (\d+)',caseSensitive:false).firstMatch(f.control)?.group(1)??'');
    }
    if(size==null)throw const MailFailure('Wiadomość nie jest już dostępna.');
    if(size>5*1024*1024)throw const MailFailure('Wiadomość przekracza 5 MB. Użyj poczty dostawcy.');
    final rows=await command('UID FETCH ${header.uid} (UID BODY.PEEK[])');
    for(final f in rows.where((f)=>forUid(f,header.uid)&&f.literals.length==1)){
      if(f.literals.single.length>5*1024*1024)throw const MailFailure('Wiadomość przekracza limit podglądu.');
      return MailBody.fromBytes(f.literals.single);
    }
    throw const MailFailure('Nie udało się pobrać wiadomości.');
  }
  String ids(MailSnapshot snap,Set<int> uids){
    if(uids.isEmpty||!uids.every((u)=>u>0&&snap.messages.any((h)=>h.uid==u)))throw const MailFailure('Nieprawidłowe zaznaczenie.');
    return uids.join(',');
  }
  Future<void> mark(MailSnapshot snap,Set<int> uids,bool seen) async{
    final sequence=ids(snap,uids);
    await verify(snap,write:true);
    await command('UID STORE $sequence ${seen?'+':'-'}FLAGS.SILENT (\\Seen)');
  }
  Future<void> move(MailSnapshot snap,Set<int> uids,MailFolder to) async{
    final sequence=ids(snap,uids);
    if(!capabilities.contains('MOVE')||to.wire==snap.folder.wire||!snap.folders.any((f)=>f.wire==to.wire))throw const MailFailure('Serwer lub folder nie obsługuje bezpiecznego przenoszenia.');
    await verify(snap,write:true);
    await command('UID MOVE $sequence ${imapQuote(to.wire)}');
  }
}
