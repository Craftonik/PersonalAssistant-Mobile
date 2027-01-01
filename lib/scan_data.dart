import 'protocol.dart';

// Everything in this class is local metadata. Only an explicitly approved
// expense is converted to the ordinary Windows-compatible budget protocol.
const scanTypes=['Dokument','Paragon'];
const scanCategories=['Zakupy','Jedzenie','Transport','Pojazdy','Studia','Podróże','Rachunki','Zdrowie','Inne'];
const maxScanText=120000;
const maxScanImageBytes=8*1024*1024;

class ScanDocument {
  final String id,path,created;
  final Json data;
  final String? budgetId;
  const ScanDocument(this.id,this.path,this.created,this.data,this.budgetId);
  String get title=>(data['title']??'').toString();
  String get type=>(data['type']??'Dokument').toString();
  String get text=>(data['text']??'').toString();
}
DateTime? strictDay(String s){
  if(!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s))return null;
  final d=DateTime.tryParse(s);
  return d!=null&&dayStamp(d)==s&&d.year>=1900&&d.year<=2200?d:null;
}
/// PLN conversion using exact integer grosze. No floating-point parsing.
int? parseMoneyCents(String input){
  var s=input.trim().replaceAll(RegExp(r'[\u00a0\u202f]'),' ');
  s=s.replaceFirst(RegExp(r'\s*(?:PLN|zł|zl)$',caseSensitive:false),'').trim();
  if(!RegExp(r'^(?:\d{1,9}|\d{1,3}(?:[ .]\d{3})+)(?:[,.]\d{1,2})?$').hasMatch(s))return null;
  final fractional=RegExp(r'([,.])(\d{1,2})$').firstMatch(s);
  final whole=fractional==null?s:s.substring(0,fractional.start);
  final w=int.tryParse(whole.replaceAll(RegExp(r'[ .]'),''));
  if(w==null)return null;
  final result=w*100+(fractional==null?0:int.parse(fractional[2]!.padRight(2,'0')));
  return result>=0&&result<=10000000000?result:null;
}
String centsText(int cents)=>'${cents~/100},${(cents%100).toString().padLeft(2,'0')}';
void validateScanData(Json d){
  if(!scanTypes.contains(d['type'])||d['title'] is! String||(d['title'] as String).trim().isEmpty||(d['title'] as String).length>200)throw const FormatException('Podaj nazwę skanu (maks. 200 znaków).');
  if(d['text'] is! String||(d['text'] as String).length>maxScanText)throw const FormatException('Rozpoznany tekst jest zbyt długi.');
  for(final key in ['merchant','date','category']){
    if(d[key] is! String||(d[key] as String).length>200)throw const FormatException('Nieprawidłowe informacje o skanie.');
  }
  if(d['date']!=''&&strictDay(d['date'] as String)==null)throw const FormatException('Nieprawidłowa data.');
  final cents=d['amount_cents'];
  if(cents!=null&&(cents is! int||cents<0||cents>10000000000))throw const FormatException('Nieprawidłowa kwota.');
}
Json scanExpense(Json d){
  validateScanData(d);
  if(d['type']!='Paragon'||d['amount_cents'] is! int||(d['amount_cents'] as int)<=0||d['date']==''||d['category']=='')throw const FormatException('Uzupełnij datę, dodatnią kwotę i kategorię paragonu.');
  final merchant=(d['merchant'] as String).trim();
  return record('budget',{
    'title':merchant.isEmpty?d['title']:merchant,'body':'Wydatek zatwierdzony na podstawie paragonu.',
    'date':'${d['date']} 12:00','flow':'Wydatek','amount':(d['amount_cents'] as int)/100,
    'category':d['category'],'status':'Opłacone','manual':true,'alert':false,'lead':0
  });
}
class ReceiptGuess{
  final String? merchant,date;
  final int? cents;
  final bool ambiguousTotal,ambiguousDate;
  const ReceiptGuess({this.merchant,this.date,this.cents,this.ambiguousTotal=false,this.ambiguousDate=false});
}
String _fold(String s){
  const from='ĄĆĘŁŃÓŚŹŻ',to='ACELNOSZZ';
  var upper=s.toUpperCase();
  for(var i=0;i<from.length;i++){upper=upper.replaceAll(from[i],to[i]);}
  return upper;
}
final _decimalMoney=RegExp(r'(?<![\d.,-])(?:\d{1,3}(?:[ .\u00a0\u202f]\d{3})+|\d{1,9})[,.]\d{2}(?![\d.,])');
List<int> _amounts(String line)=>_decimalMoney.allMatches(line).map((m)=>parseMoneyCents(m[0]!)).whereType<int>().where((x)=>x>0).toList();
bool _moneyOnly(String line)=>RegExp(r'^\s*(?:PLN|ZL)?\s*(?:\d{1,3}(?:[ .]\d{3})+|\d{1,9})[,.]\d{2}\s*(?:PLN|ZL)?\s*$').hasMatch(_fold(line));
ReceiptGuess parseReceipt(String raw){
  final lines=raw.split(RegExp(r'[\r\n]+')).map((l)=>l.trim()).where((l)=>l.isNotEmpty).take(1000).toList();
  final candidates=<int,Set<int>>{};
  final dates=<String>{};
  String? merchant;
  for(var i=0;i<lines.length;i++){
    final line=lines[i],up=_fold(line);
    // Tax subtotals, payment tender, change and line items must not become totals.
    final excluded=RegExp(r'\b(?:PTU|VAT|PODATEK|RABAT|RESZTA|GOTOWKA|KARTA|OPUST|ZAPLACONO|OSZCZEDNOSC)\b').hasMatch(up);
    var score=0;
    if(!excluded){
      if(RegExp(r'\b(?:DO\s+ZAPLATY|SUMA\s+PLN|TOTAL\s+DUE)\b').hasMatch(up))score=3;
      else if(RegExp(r'^\s*(?:SUMA|RAZEM|TOTAL|LACZNIE)\b').hasMatch(up)&&!RegExp(r'NETTO|BRUTTO\s+VAT|SPRZEDAZ').hasMatch(up))score=2;
    }
    if(score>0){
      var amounts=_amounts(line);
      if(amounts.isEmpty&&i+1<lines.length&&_moneyOnly(lines[i+1]))amounts=_amounts(lines[i+1]);
      if(amounts.isNotEmpty)candidates.putIfAbsent(score,()=> <int>{}).addAll(amounts);
    }
    for(final m in RegExp(r'\b(20\d{2})[./-](\d{2})[./-](\d{2})\b').allMatches(line)){
      final s='${m[1]}-${m[2]}-${m[3]}';if(strictDay(s)!=null)dates.add(s);
    }
    for(final m in RegExp(r'\b(\d{2})[./-](\d{2})[./-](20\d{2})\b').allMatches(line)){
      final s='${m[3]}-${m[2]}-${m[1]}';if(strictDay(s)!=null)dates.add(s);
    }
    if(merchant==null&&i<6&&RegExp(r'[A-Za-zĄĆĘŁŃÓŚŹŻąćęłńóśźż]{2,}').hasMatch(line)&&
        !RegExp(r'PARAGON|FAKTURA|NIP|REGON|KASA|UL\.|ULICA|WWW\.|HTTP|TEL\.?|^[0-9]|DZIEN|WITAMY|DZI[EĘ]KUJEMY|POTWIERDZENIE|TERMINAL|DOKUMENT|PODATEK').hasMatch(up)&&
        !RegExp(r'\b\d{2}-\d{3}\b').hasMatch(line)&&_amounts(line).isEmpty&&line.length<=100)merchant=line;
  }
  final best=candidates.isEmpty?<int>{}:candidates[(candidates.keys.toList()..sort()).last]!;
  return ReceiptGuess(merchant:merchant,date:dates.length==1?dates.single:null,cents:best.length==1?best.single:null,ambiguousTotal:best.length>1,ambiguousDate:dates.length>1);
}
