import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cryptography/cryptography.dart' show Pbkdf2, Hmac, SecretKey;
import 'package:local_auth/local_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'protocol.dart';
import 'store.dart';
import 'scan_data.dart';

const channel=MethodChannel('pl.personalassistant/device');
const vault=FlutterSecureStorage(aOptions:AndroidOptions(encryptedSharedPreferences:true));
Future<void> native(String method,[dynamic args]) async {
  if(Platform.isAndroid||Platform.isIOS) {try{await channel.invokeMethod(method,args);} on MissingPluginException {/* iOS/platform scaffold */}}
}
Future<String?> consumeReminder() async {
  if(!Platform.isAndroid&&!Platform.isIOS)return null;
  try{return await channel.invokeMethod<String>('consumeReminder');}catch(_){return null;}
}
class Security {
  final LocalAuthentication biometric=LocalAuthentication();
  String mode='none';
  int delay=0,failures=0;
  DateTime? nextTry;
  bool authenticating=false;
  Future<void> load() async {
    mode=await vault.read(key:'lock_mode')??'none';
    delay=int.tryParse(await vault.read(key:'lock_delay')??'0')??0;
    failures=int.tryParse(await vault.read(key:'pin_failures')??'0')??0;
    nextTry=DateTime.tryParse(await vault.read(key:'pin_block_until')??'');
  }
  Future<List<int>> hashPin(String pin,List<int> salt) async =>
    (await Pbkdf2(macAlgorithm:Hmac.sha256(),iterations:250000,bits:256).deriveKey(secretKey:SecretKey(utf8.encode(pin)),nonce:salt)).extractBytes();
  Future<bool> verify(String pin) async {
    if(nextTry!=null&&DateTime.now().isBefore(nextTry!))throw StateError('Zbyt wiele prób. Poczekaj chwilę.');
    final saved=await vault.read(key:'pin_verifier');
    if(saved==null)return false;
    final v=jsonDecode(saved), expected=base64Decode(v['hash'] as String);
    final actual=await hashPin(pin,base64Decode(v['salt'] as String));
    var diff=0;for(var i=0;i<actual.length;i++){diff|=actual[i]^expected[i];}
    if(diff==0){failures=0;nextTry=null;}
    else{failures++;if(failures>=5)nextTry=DateTime.now().add(Duration(seconds:(failures*5).clamp(30,300).toInt()));}
    await vault.write(key:'pin_failures',value:'$failures');
    await vault.write(key:'pin_block_until',value:nextTry?.toIso8601String()??'');
    return diff==0;
  }
  Future<void> configure(String newMode,String pin,int minutes) async{
    if(newMode!='none'){
      if(!RegExp(r'^\d{4,12}$').hasMatch(pin))throw const FormatException('PIN musi mieć 4–12 cyfr.');
      if(newMode=='bio'&&(!await biometric.canCheckBiometrics||(await biometric.getAvailableBiometrics()).isEmpty))throw StateError('Skonfiguruj biometrię w ustawieniach telefonu.');
      final salt=randomBytes(16),digest=await hashPin(pin,salt);
      await vault.write(key:'pin_verifier',value:jsonEncode({'salt':base64Encode(salt),'hash':base64Encode(digest)}));
    }else{await vault.delete(key:'pin_verifier');}
    await vault.write(key:'lock_mode',value:newMode);
    await vault.write(key:'lock_delay',value:'$minutes');
    await vault.write(key:'pin_failures',value:'0');await vault.delete(key:'pin_block_until');
    mode=newMode;delay=minutes;failures=0;nextTry=null;
  }
  Future<bool> unlockBio() async{
    authenticating=true;
    try{return await biometric.authenticate(localizedReason:'Odblokuj Personal Assistant',options:const AuthenticationOptions(biometricOnly:true,stickyAuth:true));}
    on PlatformException{return false;}
    finally{authenticating=false;}
  }
}
class DeviceFiles {
  final Store store;
  DeviceFiles(this.store);
  static const backupLimit=25*1024*1024;
  Future<Directory> get directory async=>Directory(p.join((await getApplicationDocumentsDirectory()).path,'assistant_files'))..createSync(recursive:true);
  Future<void> takePhoto(String id) async{
    final photo=await ImagePicker().pickImage(source:ImageSource.camera,imageQuality:80,maxWidth:1600,maxHeight:1600);
    if(photo==null)return;
    final photoId=newId(),dest=p.join((await directory).path,'$photoId.jpg');
    await File(photo.path).copy(dest);
    await store.addPhoto(photoId,id,dest);
  }
  Future<String> saveScan(String source,Json data) async {
    validateScanData(data);
    final src=File(source);
    if(!await src.exists()||await src.length()>maxScanImageBytes)throw const FormatException('Skan jest niedostępny lub zbyt duży.');
    final id=newId(),dest=File(p.join((await directory).path,'scan_$id.jpg'));
    await src.copy(dest.path);
    try{await store.createScan(id,dest.path,data);}catch(_){if(await dest.exists())await dest.delete();rethrow;}
    return id;
  }
  Future<void> deleteScan(String id) async {
    final path=await store.removeScan(id);
    if(path==null)return;
    final file=File(path);if(await file.exists())await file.delete();
  }
  Future<Uint8List> backupBytes(String password) async {
    if(password.runes.length<12)throw const FormatException('Hasło kopii musi mieć co najmniej 12 znaków.');
    final backup=await store.exportData(), photos=<Json>[];
    var total=0;
    for(final r in await store.photoRows()){
      final f=File(r['path'] as String);
      if(!await f.exists())continue;
      total+=await f.length();
      if(total>16*1024*1024)throw StateError('Załączniki przekraczają limit kopii (16 MB).');
      photos.add({'id':r['id'],'record_id':r['record_id'],'bytes':base64Encode(await f.readAsBytes())});
    }
    backup['photos']=photos;
    final scans=<Json>[];
    for(final r in backup['scans'] as List? ?? []){
      final file=File(r['path'] as String);
      if(!await file.exists())throw StateError('Brak pliku jednego ze skanów. Sprawdź dokumenty.');
      final length=await file.length();total+=length;
      if(length>maxScanImageBytes||total>16*1024*1024)throw StateError('Załączniki i skany przekraczają limit kopii (16 MB).');
      scans.add({'id':r['id'],'created':r['created'],'data':r['data'],'budget_id':r['budget_id'],'bytes':base64Encode(await file.readAsBytes())});
    }
    backup['scans']=scans;
    final salt=randomBytes(32);
    final c=await Cipher.fromContext('personal-assistant-backup-v1',password,salt);
    final cipher=await c.encrypt('backup',backup,limit:backupLimit);
    return Uint8List.fromList(utf8.encode(jsonEncode({'format':'PA-mobile-1','salt':base64Encode(salt),'cipher':cipher})));
  }
  Future<bool> export(String password) async{
    final bytes=await backupBytes(password);
    final result=await FilePicker.platform.saveFile(dialogTitle:'Zapisz zaszyfrowaną kopię',fileName:'PersonalAssistant_${dayStamp(DateTime.now())}.pab',bytes:bytes);
    return result!=null;
  }
  Future<Json?> selectBackup(String password) async{
    final selected=await FilePicker.platform.pickFiles(type:FileType.any,allowMultiple:false,withData:false);
    if(selected==null)return null;
    final path=selected.files.single.path;
    if(path==null)throw StateError('Brak dostępu do pliku.');
    return decodeBackup(File(path),password);
  }
  Future<Json> decodeBackup(File file,String password) async{
    if(await file.length()>36*1024*1024)throw const FormatException('Kopia jest zbyt duża.');
    final envelope=jsonDecode(await file.readAsString()) as Map;
    if(envelope['format']!='PA-mobile-1')throw const FormatException('Nieznany format kopii.');
    final salt=base64Decode(envelope['salt'] as String);if(salt.length!=32)throw const FormatException('Uszkodzona kopia.');
    return (await Cipher.fromContext('personal-assistant-backup-v1',password,salt)).decrypt('backup',envelope['cipher'] as String,limit:backupLimit);
  }
  Future<void> restore(Json data) async{
    final dir=await directory,newFiles=<Map<String,Object?>>[],newScans=<Map<String,Object?>>[];
    final created=<File>[];
    final old=await store.photoRows(),oldScans=await store.scans();
    try{
      for(final raw in data['photos'] as List? ?? []){
        final id=raw['id'] as String,recordId=raw['record_id'] as String;
        if(!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)||!validKey(recordId))throw const FormatException('Niepoprawny załącznik.');
        final f=File(p.join(dir.path,'${newId()}.jpg'));created.add(f);
        await f.writeAsBytes(base64Decode(raw['bytes'] as String),flush:true);
        newFiles.add({'id':id,'record_id':recordId,'path':f.path});
      }
      for(final raw in data['scans'] as List? ?? []){
        final id=raw['id'] as String;
        if(!RegExp(r'^[0-9a-f]{32}$').hasMatch(id))throw const FormatException('Nieprawidłowy skan.');
        final bytes=base64Decode(raw['bytes'] as String);
        if(bytes.length<4||bytes.length>maxScanImageBytes||bytes[0]!=0xff||bytes[1]!=0xd8)throw const FormatException('Nieprawidłowy plik skanu.');
        final f=File(p.join(dir.path,'scan_${newId()}.jpg'));created.add(f);
        await f.writeAsBytes(bytes,flush:true);
        newScans.add({'id':id,'path':f.path,'created':raw['created'],'data':raw['data'],'budget_id':raw['budget_id']});
      }
      await store.restoreData(data,newFiles,scans:newScans);
    }catch(_){for(final f in created){if(await f.exists())await f.delete();}rethrow;}
    for(final r in old){final f=File(r['path'] as String);if(await f.exists())await f.delete();}
    for(final r in oldScans){final f=File(r.path);if(await f.exists())await f.delete();}
  }
  Future<Directory> get autoDir async=>Directory(p.join((await directory).path,'backups'))..createSync(recursive:true);
  Future<void> beforeUpdateBackup(String password) async {
    final dir=await autoDir,file=File(p.join(dir.path,'before-update.pab'));
    final bytes=await backupBytes(password);
    final temp=File('${file.path}.tmp');await temp.writeAsBytes(bytes,flush:true);await temp.rename(file.path);
  }
  Future<bool> automaticBackup() async{
    final password=await vault.read(key:'auto_backup_password');
    if(password==null)throw StateError('Brak hasła kopii automatycznej.');
    final dir=await autoDir,file=File(p.join(dir.path,'${dayStamp(DateTime.now())}.pab'));
    if(await file.exists())return false;
    final bytes=await backupBytes(password);
    final temp=File('${file.path}.tmp');await temp.writeAsBytes(bytes,flush:true);await temp.rename(file.path);
    final backups=dir.listSync().whereType<File>().where((f)=>RegExp(r'^\d{4}-\d{2}-\d{2}\.pab$').hasMatch(p.basename(f.path))).toList()..sort((a,b)=>b.path.compareTo(a.path));
    for(final f in backups.skip(3)){await f.delete();}
    return true;
  }
}
