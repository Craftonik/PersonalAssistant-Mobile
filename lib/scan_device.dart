import 'dart:io';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'device.dart';
import 'protocol.dart';
import 'scan_data.dart';

class ScanImage{
  final String path;
  final int width,height;
  const ScanImage(this.path,this.width,this.height);
}
class ScanDraft{
  final Directory folder;
  ScanImage? original,current;
  ScanDraft(this.folder);
  static Future<ScanDraft> create() async{
    if(!Platform.isAndroid&&!Platform.isIOS)throw StateError('Skaner jest dostępny na Androidzie i iOS.');
    final base=await getTemporaryDirectory();
    // Best-effort cleanup of abandoned old drafts after an interrupted camera session.
    try{
      await for(final entry in base.list()){
        if(entry is Directory&&p.basename(entry.path).startsWith('pa_scan_')&&DateTime.now().difference((await entry.stat()).modified).inDays>=7)await entry.delete(recursive:true);
      }
    }catch(_){}
    return ScanDraft(await base.createTemp('pa_scan_'));
  }
  Future<ScanImage?> pick(ImageSource source) async{
    final photo=await ImagePicker().pickImage(source:source,imageQuality:95,maxWidth:4096,maxHeight:4096);
    if(photo==null)return null;
    // Copy from picker cache to our private draft directory; don't delete user originals.
    final input=File(p.join(folder.path,'input_${newId()}.img'));
    if(await File(photo.path).length()>64*1024*1024)throw const FormatException('Zdjęcie jest zbyt duże.');
    await File(photo.path).copy(input.path);
    try{
      final image=await _transform(input.path,prepare:true);
      original=image;current=image;
      return image;
    }finally{if(await input.exists())await input.delete();}
  }
  Future<ScanImage> _transform(String source,{bool prepare=false,int rotation=0,List<double>? crop}) async{
    final path=p.join(folder.path,'${newId()}.jpg');
    try{
      final r=await channel.invokeMapMethod<String,dynamic>(prepare?'scanPrepare':'scanTransform',{
        'input':source,'output':path,'rotation':rotation,if(crop!=null)'crop':crop,
      });
      if(r==null||r['width'] is! int||r['height'] is! int||!await File(path).exists())throw StateError('Nie otrzymano obrazu.');
      return ScanImage(path,r['width'] as int,r['height'] as int);
    }on PlatformException catch(e){throw StateError(e.message??'Nie udało się przygotować obrazu.');}
    on MissingPluginException{throw StateError('Skaner wymaga przygotowania projektu mobilnego za pomocą dołączonego skryptu.');}
  }
  Future<ScanImage> rotate() async{
    final src=current;if(src==null)throw StateError('Najpierw wybierz zdjęcie.');
    return current=await _transform(src.path,rotation:90);
  }
  Future<ScanImage> crop(List<double> rect) async{
    final src=current;if(src==null)throw StateError('Najpierw wybierz zdjęcie.');
    return current=await _transform(src.path,crop:rect);
  }
  ScanImage? reset()=>current=original;
  Future<String> recognize() async{
    final src=current;if(src==null)throw StateError('Najpierw wybierz zdjęcie.');
    try{
      final result=await channel.invokeMethod<String>('scanRecognize',{'path':src.path});
      if(result==null)throw StateError('Brak wyniku rozpoznania.');
      if(result.length>maxScanText)throw StateError('Wynik jest zbyt długi. Skanuj dokument partiami.');
      return result;
    }on PlatformException catch(e){throw StateError(e.message??'Błąd rozpoznawania tekstu.');}
    on MissingPluginException{throw StateError('Brak komponentu OCR w tej kompilacji.');}
  }
  Future<void> dispose() async {try{if(await folder.exists())await folder.delete(recursive:true);}catch(_){}}
}
