import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'mail_imap.dart';

const maxAttachmentBytes=8*1024*1024;
const maxOutgoingAttachments=10;

bool validMailbox(String address) {
  // Subset of ASCII SMTP mailboxes; never permit SMTP command syntax.
  if(address.length>254||address.codeUnits.any((c)=>c<33||c>126))return false;
  final parts=address.split('@');
  if(parts.length!=2||parts.first.length>64)return false;
  return RegExp(r"^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(?:\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*$").hasMatch(parts.first)
    &&parts.last.contains('.')&&parts.last.split('.').every((s)=>s.length<=63&&RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$').hasMatch(s));
}

List<String> parseRecipients(String text,{bool mustHave=false}) {
  if(text.trim().isEmpty&&!mustHave)return [];
  if(text.contains('\r')||text.contains('\n'))throw const MailFailure('Adresy odbiorców nie mogą zawierać nowej linii.');
  final items=text.split(RegExp('[,;]')).map((s)=>s.trim()).toList();
  if(items.length>30||!items.every(validMailbox))throw const MailFailure('Wpisz poprawne adresy e-mail ASCII, oddzielone przecinkiem lub średnikiem (maks. 30).');
  return items.toSet().toList();
}
String safeAttachmentName(String original) {
  var name=original.split(RegExp(r'[/\\]')).last.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'),'_').trim();
  if(name.length>100)name=name.substring(0,100);
  name=name.replaceAll(RegExp(r'^[. ]+|[. ]+$'),'');
  if(name.isEmpty||RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)',caseSensitive:false).hasMatch(name))name='zalacznik_$name';
  return name;
}
String? safeMessageId(String? raw) {
  final id=raw?.trim();
  if(id==null||id.length>240||!RegExp(r'^<[A-Za-z0-9.!#$%&*+/?^_=-]+@[A-Za-z0-9.-]+>$').hasMatch(id))return null;
  return id;
}
String _base64Lines(List<int> data) {
  final s=base64.encode(data);
  return [for(var i=0;i<s.length;i+=76)s.substring(i,min(i+76,s.length))].join('\r\n');
}
String _encodedSubject(String value) {
  // RFC 2047: fold at rune boundaries, <=75 characters per encoded-word.
  final words=<String>[],chunk=<int>[];
  for(final rune in value.runes){
    final b=utf8.encode(String.fromCharCode(rune));
    if(chunk.length+b.length>42){words.add('=?UTF-8?B?${base64.encode(chunk)}?=');chunk.clear();}
    chunk.addAll(b);
  }
  if(chunk.isNotEmpty)words.add('=?UTF-8?B?${base64.encode(chunk)}?=');
  return words.join('\r\n ');
}
String _nonce()=>List.generate(18,(_)=>Random.secure().nextInt(256).toRadixString(16).padLeft(2,'0')).join();
String _date(DateTime time) {
  final d=time.toUtc();
  const day=['Mon','Tue','Wed','Thu','Fri','Sat','Sun'],month=['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  String two(int n)=>n.toString().padLeft(2,'0');
  return '${day[d.weekday-1]}, ${two(d.day)} ${month[d.month-1]} ${d.year} ${two(d.hour)}:${two(d.minute)}:${two(d.second)} +0000';
}

class MailDraft{
  final List<String> to,cc,bcc;
  final String subject,text;
  final List<MailAttachment> attachments;
  final String? replyId;
  MailDraft({required this.to,this.cc=const [],this.bcc=const [],required this.subject,required this.text,this.attachments=const [],this.replyId});
  List<String> get recipients=>{...to,...cc,...bcc}.toList();
  void validate(String sender){
    if(!validMailbox(sender)||recipients.isEmpty||recipients.length>30||!recipients.every(validMailbox))throw const MailFailure('Sprawdź adres nadawcy i odbiorców (maks. 30).');
    if(subject.length>500||subject.codeUnits.any((c)=>c<32||c==127)||utf8.encode(text).length>250000)throw const MailFailure('Temat lub treść przekracza limit albo zawiera niedozwolone znaki.');
    if(text.trim().isEmpty&&attachments.isEmpty)throw const MailFailure('Dodaj treść lub załącznik.');
    if(attachments.length>maxOutgoingAttachments||attachments.fold<int>(0,(n,a)=>n+a.bytes.length)>maxAttachmentBytes)throw const MailFailure('Maksymalnie 10 plików, razem do 8 MiB.');
  }
  String render(String sender,{DateTime? now}){
    validate(sender);
    final token=_nonce(),boundary='pa_$token',id=safeMessageId(replyId);
    final out=StringBuffer();
    void line(String s)=>out.write('$s\r\n');
    line('From: $sender');
    // Keep Bcc only in envelope. Fold long address lists.
    if(to.isNotEmpty)line('To: ${to.join(',\r\n ')}');else line('To: undisclosed-recipients:;');
    if(cc.isNotEmpty)line('Cc: ${cc.join(',\r\n ')}');
    line('Subject: ${_encodedSubject(subject)}');
    line('Date: ${_date(now??DateTime.now())}');
    line('Message-ID: <$token@${sender.split('@').last}>');
    if(id!=null){line('In-Reply-To: $id');line('References: $id');}
    line('MIME-Version: 1.0');
    if(attachments.isNotEmpty){line('Content-Type: multipart/mixed; boundary="$boundary"');line('');line('--$boundary');}
    line('Content-Type: text/plain; charset=UTF-8');
    line('Content-Transfer-Encoding: base64');
    line('');line(_base64Lines(utf8.encode(text.replaceAll(RegExp(r'\r\n|\r|\n'),'\r\n'))));
    for(final a in attachments){
      final name=safeAttachmentName(a.name);
      line('--$boundary');line('Content-Type: application/octet-stream');
      line('Content-Disposition: attachment;');line(' filename="$name"');
      line('Content-Transfer-Encoding: base64');line('');line(_base64Lines(a.bytes));
    }
    if(attachments.isNotEmpty)line('--$boundary--');
    return out.toString();
  }
}

String smtpData(String mime) {
  final normalized=mime.replaceAll(RegExp(r'\r\n|\r|\n'),'\r\n');
  final stuffed=normalized.replaceAllMapped(RegExp(r'(^|\r\n)\.'),(m)=>'${m.group(1)}..');
  return '$stuffed${stuffed.endsWith('\r\n')?'':'\r\n'}.\r\n';
}
class SmtpReply{
  final int code;
  final List<String> lines;
  const SmtpReply(this.code,this.lines);
}
class SmtpReader{
  final StreamIterator<List<int>> _input;
  List<int> _chunk=const [];
  int _pos=0;
  SmtpReader(Stream<List<int>> input):_input=StreamIterator(input);
  Future<String> _line() async{
    final bytes=<int>[];
    while(true){
      if(_pos>=_chunk.length){
        if(!await _input.moveNext().timeout(const Duration(seconds:20)))throw const MailFailure('Serwer SMTP zakończył połączenie.');
        _chunk=_input.current;_pos=0;continue;
      }
      final b=_chunk[_pos++];bytes.add(b);
      if(bytes.length>4096)throw const MailFailure('Zbyt długa odpowiedź SMTP.');
      if(b==10){
        if(bytes.length<2||bytes[bytes.length-2]!=13)throw const MailFailure('Nieprawidłowa odpowiedź SMTP.');
        return latin1.decode(bytes.sublist(0,bytes.length-2));
      }
    }
  }
  Future<SmtpReply> reply() async{
    int? code;final lines=<String>[];
    while(lines.length<100){
      final line=await _line();
      final m=RegExp(r'^(\d{3})(?:([- ])(.*))?$').firstMatch(line);
      if(m==null)throw const MailFailure('Nieprawidłowa odpowiedź SMTP.');
      final c=int.parse(m.group(1)!);
      if(code!=null&&code!=c)throw const MailFailure('Niespójna odpowiedź SMTP.');
      code=c;lines.add(m.group(3)??'');
      if(m.group(2)!='-')return SmtpReply(code,lines);
    }
    throw const MailFailure('Zbyt wiele odpowiedzi SMTP.');
  }
  Future<void> close()=>_input.cancel();
}

class SmtpUncertain extends MailFailure{
  const SmtpUncertain():super('Brak potwierdzenia po wysłaniu danych. Wiadomość mogła zostać przyjęta. Sprawdź pocztę dostawcy przed ponownym wysłaniem.');
}

class SmtpSession{
  final SecureSocket _socket;
  final SmtpReader _reader;
  bool _closed=false;
  SmtpSession._(this._socket):_reader=SmtpReader(_socket);
  Future<SmtpReply> _command(String command) async{
    _socket.add(ascii.encode('$command\r\n'));
    await _socket.flush();
    return _reader.reply();
  }
  static void _expect(SmtpReply r,Set<int> allowed,String message){
    if(!allowed.contains(r.code))throw MailFailure('$message (SMTP ${r.code}).');
  }
  static Future<SmtpSession> connect(MailAccount a) async{
    a.validate();
    if(a.smtpHost.isEmpty)throw const MailFailure('Najpierw skonfiguruj serwer poczty wychodzącej TLS.');
    final socket=await SecureSocket.connect(a.smtpHost,a.smtpPort,timeout:const Duration(seconds:15));
    final s=SmtpSession._(socket);
    try{
      await (()async{
        _expect(await s._reader.reply(),{220},'Serwer SMTP niedostępny');
        final ehlo=await s._command('EHLO personal-assistant.local');
        _expect(ehlo,{250},'Serwer nie obsługuje ESMTP');
        final auth=<String>{};
        for(final l in ehlo.lines){
          final m=RegExp(r'^AUTH[ =](.*)$',caseSensitive:false).firstMatch(l);
          if(m!=null)auth.addAll(m.group(1)!.toUpperCase().split(RegExp(r'\s+')));
        }
        if(auth.contains('PLAIN')){
          final token=base64.encode(utf8.encode('\u0000${a.address}\u0000${a.password}'));
          var r=await s._command('AUTH PLAIN $token');
          if(r.code==334)r=await s._command(token);
          _expect(r,{235},'Logowanie SMTP odrzucone');
        }else if(auth.contains('LOGIN')){
          _expect(await s._command('AUTH LOGIN'),{334},'Logowanie SMTP odrzucone');
          _expect(await s._command(base64.encode(utf8.encode(a.address))),{334},'Logowanie SMTP odrzucone');
          _expect(await s._command(base64.encode(utf8.encode(a.password))),{235},'Logowanie SMTP odrzucone');
        }else{throw const MailFailure('Serwer SMTP wymaga innej metody logowania (np. OAuth). Użyj oficjalnej poczty dostawcy.');}
      })().timeout(const Duration(seconds:45),onTimeout:(){socket.destroy();throw const MailFailure('Przekroczono czas logowania SMTP.');});
      return s;
    }catch(_){await s.close();rethrow;}
  }
  Future<void> send(MailAccount a,MailDraft draft,{required bool Function() permitted}) async{
    final mime=draft.render(a.address);
    var startedData=false,confirmed=false,rejected=false;
    void guard(){if(!permitted())throw const MailFailure('Wysyłanie anulowane z powodu blokady aplikacji.');}
    try{
      await (()async{
        guard();
        _expect(await _command('MAIL FROM:<${a.address}>'),{250},'Nadawca odrzucony');
        for(final recipient in draft.recipients){
          guard();_expect(await _command('RCPT TO:<$recipient>'),{250,251,252},'Co najmniej jeden odbiorca został odrzucony; wiadomość nie została przesłana');
        }
        guard();_expect(await _command('DATA'),{354},'Serwer nie przyjął polecenia DATA');
        guard();startedData=true;
        _socket.add(ascii.encode(smtpData(mime)));
        await _socket.flush();
        final result=await _reader.reply();
        if(result.code==250){confirmed=true;return;}
        if(result.code>=400&&result.code<=599){rejected=true;throw MailFailure('Serwer odrzucił wiadomość (SMTP ${result.code}).');}
        throw const SmtpUncertain();
      })().timeout(const Duration(seconds:90),onTimeout:(){_socket.destroy();throw const MailFailure('Przekroczono czas wysyłania SMTP.');});
    }catch(_){if(startedData&&!confirmed&&!rejected)throw const SmtpUncertain();rethrow;}
  }
  Future<void> close() async{if(_closed)return;_closed=true;_socket.destroy();try{await _reader.close();}catch(_){}}
}
