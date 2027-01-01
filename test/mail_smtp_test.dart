import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/mail_imap.dart';
import 'package:personal_assistant/mail_smtp.dart';

void main(){
  test('old account migrates without SMTP and new configuration round trips',(){
    final old=MailAccount.fromJson({'address':'a@example.org','host':'imap.example.org','port':993,'password':'test'});
    expect(old.smtpHost,'');expect(old.smtpPort,465);
    final a=MailAccount.fromJson(const MailAccount('a@example.org','imap.example.org',993,'test',smtpHost:'smtp.example.org').toJson());
    expect(a.smtpHost,'smtp.example.org');a.validate();
    expect(()=>const MailAccount('a@example.org','imap.example.org',993,'test',smtpHost:'https://example.org').validate(),throwsA(isA<MailFailure>()));
  });
  test('validates envelopes and rejects injected commands',(){
    expect(parseRecipients('a+b@example.org; c@example.org,a+b@example.org'),['a+b@example.org','c@example.org']);
    for(final address in ['a@example.org\r\nDATA','a@example.org>','a..b@example.org','a@-example.org','a@example.org\nBcc:x@y.org']){
      expect(validMailbox(address),false);
      expect(()=>parseRecipients(address),throwsA(isA<MailFailure>()));
    }
    expect(()=>MailDraft(to:['a@example.org'],subject:'x\r\nBcc: other@example.org',text:'Hi').render('me@example.org'),throwsA(isA<MailFailure>()));
    expect(()=>MailDraft(to:[],subject:'x',text:'Hi').render('me@example.org'),throwsA(isA<MailFailure>()));
  });
  test('MIME serialization, Bcc hidden, UTF-8 body, reply and attachment',(){
    final draft=MailDraft(to:['a@example.org'],cc:['cc@example.org'],bcc:['hidden@example.org'],subject:'Zażółć gęślą jaźń',text:'Dzień dobry',
      replyId:'<abc@example.org>',attachments:[MailAttachment('test.bin',Uint8List.fromList([0,1,2,255]))]);
    final rendered=draft.render('me@example.org',now:DateTime.utc(2027,1,1));
    expect(draft.recipients,contains('hidden@example.org'));
    expect(rendered,isNot(contains('hidden@example.org')));
    expect(rendered,contains('In-Reply-To: <abc@example.org>'));
    expect(rendered,contains('Date: Fri, 01 Jan 2027'));
    expect(rendered,contains(base64.encode(utf8.encode('Dzień dobry'))));
    expect(rendered,contains('AAEC/w=='));
    expect(rendered.split('\r\n').every((l)=>l.length<998),true);
    final parsed=MailBody.fromBytes(Uint8List.fromList(ascii.encode(rendered)));
    expect(parsed.text,contains('Dzień dobry'));
    expect(parsed.attachments.single.bytes,[0,1,2,255]);
  });
  test('safe filenames and untrusted message ids',(){
    expect(safeAttachmentName('../../secret.txt'),'secret.txt');
    expect(safeAttachmentName(r'..\CON'),'zalacznik_CON');
    expect(safeMessageId('<a@example.org>\r\nBcc:x@y.org'),isNull);
  });
  test('SMTP dot stuffing and multiline response fragmentation',()async{
    expect(smtpData('hello\n.\n..x'),'hello\r\n..\r\n...x\r\n.\r\n');
    final reader=SmtpReader(Stream.fromIterable(ascii.encode('250-example\r\n250-AUTH PLAIN LOGIN\r\n250 SIZE 1234\r\n235 ok\r\n').map((b)=>[b])));
    final greeting=await reader.reply();
    expect(greeting.code,250);expect(greeting.lines,contains('AUTH PLAIN LOGIN'));
    expect((await reader.reply()).code,235);await reader.close();
  });
  test('SMTP response code mismatch fails safely',()async{
    final r=SmtpReader(Stream.value(ascii.encode('250-hello\r\n550 rejected\r\n')));
    await expectLater(r.reply(),throwsA(isA<MailFailure>()));await r.close();
  });
  test('reply-to and filename extraction from untrusted incoming mail',(){
    final body=MailBody.fromBytes(Uint8List.fromList(ascii.encode('From: A <a@example.org>\r\nReply-To: reply@example.org\r\nMessage-ID: <xyz@example.org>\r\nContent-Type: text/plain\r\n\r\nHello')));
    expect(body.replyTo,'reply@example.org');expect(body.messageId,'<xyz@example.org>');
  });
}
