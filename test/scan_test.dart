import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/scan_data.dart';
import 'package:personal_assistant/protocol.dart';

void main(){
  test('Paragon polski: suma brutto, a nie VAT, karta czy reszta',(){
    final parsed=parseReceipt('''
SKLEP TESTOWY
ul. Przykładowa 10
NIP 1234567890
2027-01-02 12:31
PARAGON FISKALNY
Produkt 10,00
SUMA PTU 2,30
SUMA PLN 48,90
KARTA 48,90
RESZTA 0,00
''');
    expect(parsed.merchant,'SKLEP TESTOWY');
    expect(parsed.date,'2027-01-02');
    expect(parsed.cents,4890);
  });
  test('Przeniesiona suma, separator tysięcy i data PL',(){
    final parsed=parseReceipt('SKLEP ABC\nPARAGON FISKALNY\n28.02.2027\nDO ZAPŁATY\n1 234,56 PLN');
    expect(parsed.cents,123456);
    expect(parsed.date,'2027-02-28');
  });
  test('Nie rozpoznaje dowolnej ceny ani kwoty podatku jako sumy',(){
    final parsed=parseReceipt('PARAGON FISKALNY\nSUMA PTU 23,00\nGOTÓWKA 100,00\nKARTA 100,00');
    expect(parsed.cents,isNull);
  });
  test('Dwie sprzeczne sumy i daty wymagają weryfikacji',(){
    final parsed=parseReceipt('SUMA PLN 48,90\nDO ZAPŁATY 49,90\n2027-01-02\n03.01.2027');
    expect(parsed.cents,isNull);
    expect(parsed.ambiguousTotal,isTrue);
    expect(parsed.date,isNull);
    expect(parsed.ambiguousDate,isTrue);
  });
  test('Grosze: przecinek, kropka, grupowanie, jedna cyfra i odrzucanie śmieci',(){
    expect(parseMoneyCents('1.234,56 zł'),123456);
    expect(parseMoneyCents('12,3'),1230);
    expect(parseMoneyCents('19.99'),1999);
    expect(parseMoneyCents('19'),1900);
    expect(parseMoneyCents('-19,99'),isNull);
    expect(parseMoneyCents('12,345'),isNull);
    expect(parseMoneyCents('x 10 zł'),isNull);
    expect(strictDay('2027-02-29'),isNull);
    expect(strictDay('2028-02-29'),isNotNull);
  });
  test('Dopiero zatwierdzony paragon daje zwykły rekord budżetu; brak obrazu i OCR',(){
    final data=<String,dynamic>{'title':'Skan testowy','type':'Paragon','merchant':'Sklep','date':'2027-01-02','amount_cents':4890,'category':'Zakupy','text':'Przykładowy lokalny tekst'};
    final value=scanExpense(data);
    final id=derived(['scan_expense','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']);
    validateRecord(id,value);
    expect(value['kind'],'budget');
    expect(value['data']['amount'],48.90);
    expect(value['data']['flow'],'Wydatek');
    expect(value['data']['status'],'Opłacone');
    expect(canonical(value).contains('Przykładowy lokalny tekst'),isFalse);
    expect(()=>scanExpense({...data,'date':''}),throwsFormatException);
    expect(()=>scanExpense({...data,'type':'Dokument'}),throwsFormatException);
  });
}
