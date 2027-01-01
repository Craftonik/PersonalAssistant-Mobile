import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'protocol.dart';
import 'recurrence.dart';
import 'scan_data.dart';

class Entry {
  final String id;
  final Json value;
  const Entry(this.id,this.value);
  String get kind=>value['kind'] as String? ?? '';
  Json get data=>Map<String,dynamic>.from(value['data'] as Map? ?? {});
  Json get links=>Map<String,dynamic>.from(value['refs'] as Map? ?? {});
  bool get deleted=>value['deleted']==true;
  String get title=>(data['title']??'').toString();
}
class Store {
  final Database db;
  Store(this.db);
  static Future<Store> open() async {
    final db=await openDatabase(p.join(await getDatabasesPath(),'assistant_mobile.sqlite3'),version:2,onUpgrade:(d,oldVersion,newVersion) async {
      if(oldVersion<2)await _createScans(d);
    },onCreate:(d,_) async {
      await d.execute('CREATE TABLE records (id TEXT PRIMARY KEY, payload TEXT NOT NULL, base TEXT NOT NULL DEFAULT "")');
      await d.execute('CREATE TABLE preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      await d.execute('CREATE TABLE conflicts (id TEXT PRIMARY KEY, local TEXT, cloud TEXT, choice TEXT NOT NULL DEFAULT "")');
      await d.execute('CREATE TABLE photos (id TEXT PRIMARY KEY, path TEXT NOT NULL, record_id TEXT NOT NULL)');
      await _createScans(d);
    });
    return Store(db);
  }
  static Future<void> _createScans(DatabaseExecutor d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS scans (id TEXT PRIMARY KEY, path TEXT NOT NULL, created TEXT NOT NULL, data TEXT NOT NULL, budget_id TEXT)');
  }
  ScanDocument _scan(Map<String,Object?> row)=>ScanDocument(row['id'] as String,row['path'] as String,row['created'] as String,Map<String,dynamic>.from(jsonDecode(row['data'] as String)),row['budget_id'] as String?);
  Future<List<ScanDocument>> scans() async => (await db.query('scans',orderBy:'created DESC')).map(_scan).toList();
  Future<ScanDocument?> scan(String id) async {
    final rows=await db.query('scans',where:'id=?',whereArgs:[id]);return rows.isEmpty?null:_scan(rows.single);
  }
  Future<void> createScan(String id,String path,Json data) async {
    if(!RegExp(r'^[0-9a-f]{32}$').hasMatch(id))throw const FormatException('Niepoprawny identyfikator skanu.');
    validateScanData(data);
    await db.insert('scans',{'id':id,'path':path,'created':DateTime.now().toIso8601String(),'data':canonical(data)});
  }
  Future<void> updateScan(String id,String expected,Json data) async {
    validateScanData(data);
    final count=await db.update('scans',{'data':canonical(data)},where:'id=? AND data=?',whereArgs:[id,expected]);
    if(count!=1)throw StateError('Skan zmienił się w czasie edycji.');
  }
  Future<String> approveScanExpense(String id,Json expected) async {
    return db.transaction((tx) async{
      final rows=await tx.query('scans',where:'id=?',whereArgs:[id]);
      if(rows.isEmpty)throw StateError('Skan nie jest dostępny.');
      final scan=_scan(rows.single);
      if(canonical(scan.data)!=canonical(expected))throw StateError('Dane paragonu zmieniły się. Otwórz ponownie.');
      if(scan.budgetId!=null)throw StateError('Ten skan został już powiązany z budżetem.');
      final entryId=derived(['scan_expense',id]),value=scanExpense(scan.data);
      validateRecord(entryId,value,local:true);
      if((await tx.query('records',where:'id=?',whereArgs:[entryId])).isNotEmpty)throw StateError('Wydatek o tym identyfikatorze już istnieje.');
      await tx.insert('records',{'id':entryId,'payload':canonical(value)});
      await tx.update('scans',{'budget_id':entryId},where:'id=?',whereArgs:[id]);
      return entryId;
    });
  }
  Future<String?> removeScan(String id) async=>db.transaction((tx) async{
    final rows=await tx.query('scans',where:'id=?',whereArgs:[id]);
    if(rows.isEmpty)return null;
    await tx.delete('scans',where:'id=?',whereArgs:[id]);
    return rows.single['path'] as String;
  });
  Future<List<Entry>> entries() async => (await db.query('records')).map((r)=>Entry(r['id'] as String,Map<String,dynamic>.from(jsonDecode(r['payload'] as String)))).where((e)=>!isPurged(e.value)).toList();
  Future<Map<String,Json>> values() async => {for(final r in await db.query('records')) r['id'] as String : Map<String,dynamic>.from(jsonDecode(r['payload'] as String))};
  Future<dynamic> pref(String key,[dynamic fallback]) async {
    final r=await db.query('preferences',where:'key=?',whereArgs:[key]);
    return r.isEmpty?fallback:jsonDecode(r.first['value'] as String);
  }
  Future<void> setPref(String key,dynamic v) async { await db.insert('preferences',{'key':key,'value':jsonEncode(v)},conflictAlgorithm:ConflictAlgorithm.replace); }
  Future<void> save(String id,Json value,{Json? expected,bool compare=false}) async {
    validateRecord(id,value,local:true);
    await db.transaction((tx) async {
      final row=await tx.query('records',where:'id=?',whereArgs:[id]);
      if(compare&&(row.isEmpty?'':digest(jsonDecode(row.first['payload'] as String)))!=digest(expected)) {
        throw StateError('Wpis zmienił się w czasie edycji. Otwórz go ponownie.');
      }
      if(row.isEmpty) { await tx.insert('records',{'id':id,'payload':canonical(value)}); }
      else { await tx.update('records',{'payload':canonical(value)},where:'id=?',whereArgs:[id]); }
    });
  }
  /// Generate occurrences and advance plan cursors in one SQLite transaction.
  Future<Generation> generateDue(DateTime now) async => db.transaction((tx) async {
    final rows=await tx.query('records');
    final values={for(final row in rows) row['id'] as String:Map<String,dynamic>.from(jsonDecode(row['payload'] as String))};
    final blocked=(await tx.query('conflicts',columns:['id'])).map((r)=>r['id'] as String).toSet();
    final batch=generatePayments(values,now,blocked:blocked);
    for(final e in batch.writes.entries){
      validateRecord(e.key,e.value,local:true);
      if(values.containsKey(e.key)){
        await tx.update('records',{'payload':canonical(e.value)},where:'id=?',whereArgs:[e.key]);
      }else{
        await tx.insert('records',{'id':e.key,'payload':canonical(e.value)});
      }
    }
    return batch;
  });
  /// Changes waiting for the cloud; local-only items are reported independently.
  Future<bool> quickCheck() async {
    final rows=await db.rawQuery('PRAGMA quick_check(1)');
    return rows.length==1&&rows.single.values.length==1&&rows.single.values.first=='ok';
  }
  Future<Map<String,int>> queueStatus() async {
    final s=await snapshot();
    var pending=0,excluded=0;
    for(final e in s.records.entries){
      if(!included(e.value)){excluded++;continue;}
      if(digest(e.value)!=(s.base[e.key]??''))pending++;
    }
    return {'pending':pending,'excluded':excluded,'conflicts':s.conflicts.length};
  }
  Future<List<Map<String,Object?>>> photoRows([String? id]) async => db.query('photos',where:id==null?null:'record_id=?',whereArgs:id==null?null:[id]);
  Future<void> addPhoto(String id,String recordId,String path) async {
    await db.insert('photos',{'id':id,'path':path,'record_id':recordId});
  }
  Future<void> removePhoto(String id) async { await db.delete('photos',where:'id=?',whereArgs:[id]); }
  Future<List<Map<String,Object?>>> conflicts() => db.query('conflicts');
  Future<void> choose(String id,String choice) async { await db.update('conflicts',{'choice':choice},where:'id=?',whereArgs:[id]); }
  Future<Snapshot> snapshot() async {
    return db.transaction((tx) async {
      final rows=await tx.query('records');
      return Snapshot({for(final r in rows) r['id'] as String: Map<String,dynamic>.from(jsonDecode(r['payload'] as String))},
          {for(final r in rows) r['id'] as String:r['base'] as String},
          {for(final r in await tx.query('conflicts')) r['id'] as String:r});
    });
  }
  Future<bool> apply(String id,String mode,Json? before,Json? remote) async {
    return db.transaction((tx) async {
      final rows=await tx.query('records',where:'id=?',whereArgs:[id]);
      final current=rows.isEmpty?null:Map<String,dynamic>.from(jsonDecode(rows.first['payload'] as String));
      if(mode!='base'&&digest(current)!=digest(before)) return false;
      if(mode=='conflict') {
        final old=await tx.query('conflicts',where:'id=?',whereArgs:[id]);
        final l=canonical(before),r=canonical(remote);
        final choice=old.isNotEmpty&&old.first['local']==l&&old.first['cloud']==r?old.first['choice']:'';
        await tx.insert('conflicts',{'id':id,'local':l,'cloud':r,'choice':choice},conflictAlgorithm:ConflictAlgorithm.replace);
        return true;
      }
      if(remote==null) return false;
      if(current!=null&&!isPurged(current)&&!isPurged(remote)&&current['kind']!=remote['kind']) {
        throw StateError('Niezgodny typ wpisu. Synchronizacja zatrzymana.');
      }
      if(rows.isEmpty) {
        await tx.insert('records',{'id':id,'payload':canonical(remote),'base':digest(remote)});
      } else {
        await tx.update('records',{'base':digest(remote),if(mode=='pull') 'payload':canonical(remote)},where:'id=?',whereArgs:[id]);
      }
      await tx.delete('conflicts',where:'id=?',whereArgs:[id]);
      return true;
    });
  }
  Future<Json> exportData() async => db.transaction((tx) async { final b=await tx.query('preferences',where:'key=?',whereArgs:['binding']); return {'v':2,'records':await tx.query('records'),'scans':await tx.query('scans'),'binding':b.isEmpty?null:b.first['value']}; });
  Future<void> restoreData(Json backup,List<Map<String,Object?>> photos,{List<Map<String,Object?>> scans=const []}) async {
    if(![1,2].contains(backup['v'])||backup['records'] is! List) throw const FormatException('Niezgodna kopia.');
    final records=(backup['records'] as List).map((r)=>Map<String,Object?>.from(r as Map)).toList();
    final ids=<String>{};
    for(final row in records) {
      final id=row['id'] as String;
      if(!ids.add(id)||row['base'] is! String) throw const FormatException('Uszkodzona kopia.');
      validateRecord(id,Map<String,dynamic>.from(jsonDecode(row['payload'] as String)),local:true);
    }
    final scanIds=<String>{};
    for(final row in scans){
      final id=row['id'] as String;
      if(!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)||!scanIds.add(id)||DateTime.tryParse(row['created'] as String)==null||
          (row['budget_id']!=null&&(!validKey(row['budget_id'] as String)||row['budget_id']!=derived(['scan_expense',id]))))throw const FormatException('Uszkodzona kopia skanów.');
      validateScanData(Map<String,dynamic>.from(jsonDecode(row['data'] as String)));
    }
    await db.transaction((tx) async{
      await tx.delete('records'); await tx.delete('conflicts'); await tx.delete('photos'); await tx.delete('scans');
      for(final scan in scans){await tx.insert('scans',scan);}
      for(final r in records) { await tx.insert('records',{'id':r['id'],'payload':r['payload'],'base':r['base']}); }
      for(final r in photos) { if(ids.contains(r['record_id'])) await tx.insert('photos',r); }
      await tx.delete('preferences',where:'key=?',whereArgs:['binding']);
      if(backup['binding'] is String) await tx.insert('preferences',{'key':'binding','value':backup['binding']});
    });
  }
}
class Snapshot {
  final Map<String,Json> records;
  final Map<String,String> base;
  final Map<String,Map<String,Object?>> conflicts;
  const Snapshot(this.records,this.base,this.conflicts);
}
