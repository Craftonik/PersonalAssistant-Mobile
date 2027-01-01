import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/mail_imap.dart';
void main(){
  test('quotes credentials without permitting command injection',(){
    expect(imapQuote('mail@example.org'),'"mail@example.org"');
    expect(imapQuote('a"b'),r'"a\"b"');
    expect(()=>imapQuote('a\r\nUID STORE'),throwsA(isA<MailFailure>()));
    expect(()=>const MailAccount('a@b.pl','https://server',993,'x').validate(),throwsA(isA<MailFailure>()));
  });
  test('reader handles split and embedded literals without treating body as IMAP',()async{
    final body='Subject: Test\r\nFrom: a@example.org\r\n\r\nA2 OK\r\n';
    final data=ascii.encode('* 8 FETCH (UID 42 FLAGS (\\Seen) RFC822.SIZE 500 BODY[HEADER.FIELDS (FROM SUBJECT DATE)] {${body.length}}\r\n$body)\r\nA1 OK done\r\n');
    final reader=ImapReader(Stream.fromIterable(data.map((b)=>[b])));
    final frame=await reader.frame();
    expect(latin1.decode(frame.literals.single),body);
    final header=MailHeader.fromFrame(frame);
    expect(header.uid,42);expect(header.size,500);expect(header.seen,true);expect(header.subject,'Test');
    expect(ImapSession.forUid(frame,42),true);
    expect(ImapSession.forUid(frame,4),false);
    expect((await reader.frame()).control,'A1 OK done');
    await reader.close();
  });
  test('reader rejects oversized advertised literal',()async{
    final reader=ImapReader(Stream.value(ascii.encode('* 1 FETCH (BODY[] {999999999}\r\n')));
    await expectLater(reader.frame(maxBytes:1024),throwsA(isA<MailFailure>()));
    await reader.close();
  });
  test('modified UTF7 mailbox display only; wire stays separate',(){
    expect(mailboxName('A&-B'),'A&B');
    expect(mailboxName('&AMk-'),'É');
  });
  test('plain text preferred, HTML fallback never renders active content',(){
    final data=Uint8List.fromList(utf8.encode('From: a@example.org\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<html><body><p>Witaj</p><script>hidden_payload()</script><img src="https://example.org/pixel"></body></html>'));
    final body=MailBody.fromBytes(data).text;
    expect(body,contains('Witaj'));expect(body,isNot(contains('hidden_payload')));expect(body,isNot(contains('example.org/pixel')));
  });
}
