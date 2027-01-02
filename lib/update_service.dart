import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'device.dart';
import 'store.dart';
import 'update_protocol.dart';

class UpdateService extends ChangeNotifier {
  final Store store;
  UpdateService(this.store);
  String repository = '', version = '0.8.0', status = 'Nie skonfigurowano źródła.';
  int installedCode = 10;
  bool automatic = true, wifiOnly = true, backup = true, checking = false, downloading = false;
  bool installing = false, ready = false, _disposed = false, _cancelled = false;
  int ignored = 0;
  DateTime? lastCheck;
  AppRelease? release;
  double progress = 0;
  HttpClient? _client;
  bool get busy => checking || downloading || installing;
  bool get available => release != null && release!.code > ignored;
  bool get supported => Platform.isAndroid;
  bool get ios => Platform.isIOS;
  bool get canCheck => supported || ios;
  String get assetName => ios ? ipaAssetName : apkAssetName;
  void _changed() { if (!_disposed) notifyListeners(); }

  Future<void> load() async {
    repository = await store.pref('update_repository', '');
    automatic = await store.pref('update_automatic', true);
    wifiOnly = await store.pref('update_wifi', true);
    backup = await store.pref('update_backup', true);
    ignored = await store.pref('update_ignored', 0);
    lastCheck = DateTime.tryParse(await store.pref('update_checked', ''));
    status = repository.isEmpty ? 'Nie skonfigurowano źródła.' : 'Sprawdź dostępność aktualizacji.';
    if (!canCheck) return;
    try {
      if (supported) {
        final info = await channel.invokeMapMethod<String, dynamic>('updateInfo');
        if (info == null) throw StateError('Brak informacji o wersji.');
        version = info['version'] as String; installedCode = info['code'] as int;
      }
      final cached = await store.pref('update_last_release');
      if (cached != null && repository.isNotEmpty) {
        try {
          release = AppRelease.parse(cached, repository, installedCode, assetName: assetName);
          final latest = release;
          if (latest != null) {
            if (supported) {
              final file = await _file(latest);
              ready = await file.exists() && await file.length() == latest.bytes;
            }
            status = latest.code <= ignored ? 'Pominięto tę wersję.' : 'Dostępna aktualizacja (ostatnie sprawdzenie).';
          } else {
            status = 'Masz aktualną wersję według ostatniego sprawdzenia.';
          }
        } catch (_) { release = null; ready = false; }
      }
    } catch (_) {
      status = 'Brak informacji o zainstalowanej wersji.';
    }
  }

  Future<void> configure(String value) async {
    if (busy) return;
    final repo = normalizeRepository(value);
    if (repo == repository) return;
    await store.setPref('update_repository', repo);
    await store.setPref('update_checked', '');
    await store.setPref('update_last_release', null);
    await store.setPref('update_ignored', 0);
    repository = repo; ignored = 0; lastCheck = null; release = null; ready = false;
    await store.setPref('update_notified', 0);
    status = repo.isEmpty ? 'Nie skonfigurowano źródła.' : 'Źródło zapisane.';
    _changed();
  }
  Future<void> setting(String key, bool value) async {
    if (busy) return;
    await store.setPref(key, value);
    if (key == 'update_automatic') automatic = value;
    if (key == 'update_wifi') wifiOnly = value;
    if (key == 'update_backup') backup = value;
    _changed();
  }
  Future<void> skip() async {
    if (busy || release == null) return;
    ignored = release!.code; await store.setPref('update_ignored', ignored); _changed();
  }
  Future<void> showSkipped() async {
    ignored = 0; await store.setPref('update_ignored', 0); _changed();
  }
  HttpClient _newClient() => HttpClient()..connectionTimeout = const Duration(seconds: 15);
  Future<HttpClientResponse> _request(HttpClient client, Uri uri, Set<String> hosts, {bool api = false}) async {
    for (var i = 0; i < 6; i++) {
      if (!trustedHttps(uri, hosts)) throw const FormatException('Niedozwolony adres aktualizacji.');
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 20));
      req.followRedirects = false;
      req.headers.set('User-Agent', 'PersonalAssistant-Mobile');
      req.headers.set('Accept-Encoding', 'identity');
      req.headers.set('Accept', api ? 'application/vnd.github+json' : 'application/octet-stream');
      final res = await req.close().timeout(const Duration(seconds: 25));
      if ([301, 302, 303, 307, 308].contains(res.statusCode)) {
        final next = res.headers.value('location');
        if (next == null) throw const FormatException('Niepoprawne przekierowanie.');
        // Stop reading redirect bodies; a new request is explicitly validated.
        final sub = res.listen((_) {}); await sub.cancel();
        uri = uri.resolve(next); continue;
      }
      return res;
    }
    throw const FormatException('Zbyt wiele przekierowań.');
  }

  Future<void> check({bool manual = false, bool notify = false}) async {
    if (!canCheck || busy || repository.isEmpty || (!manual && !automatic)) return;
    final now = DateTime.now();
    if (!manual && lastCheck != null && !now.isBefore(lastCheck!) && now.difference(lastCheck!) < const Duration(hours: 24)) return;
    checking = true; status = 'Sprawdzanie…'; _changed();
    final client = _newClient(); _client = client;
    try {
      lastCheck = now; await store.setPref('update_checked', now.toIso8601String());
      if (supported) {
        final info = await channel.invokeMapMethod<String, dynamic>('updateInfo');
        if (info == null) throw StateError('Brak informacji o wersji.');
        version = info['version'] as String; installedCode = info['code'] as int;
      }
      final response = await _request(client, Uri.https('api.github.com', '/repos/$repository/releases/latest'), {'api.github.com'}, api: true);
      if (response.statusCode == 404) throw const FormatException('Nie znaleziono publicznego stabilnego wydania. Sprawdź repozytorium.');
      if (response.statusCode == 403 || response.statusCode == 429) throw const FormatException('Limit zapytań GitHub. Spróbuj później.');
      if (response.statusCode != 200) throw const FormatException('GitHub jest chwilowo niedostępny.');
      final body = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        if (body.length + chunk.length > 1024 * 1024) throw const FormatException('Za duża odpowiedź serwera.');
        body.addAll(chunk);
      }
      final raw = jsonDecode(utf8.decode(body));
      release = AppRelease.parse(raw, repository, installedCode, assetName: assetName);
      await store.setPref('update_last_release', raw);
      ready = false; progress = 0;
      final latest = release;
      if (latest != null) {
        if (supported) {
          final file = await _file(latest);
          ready = await file.exists() && await file.length() == latest.bytes;
        }
        status = latest.code <= ignored ? 'Pominięto tę wersję.' : 'Dostępna aktualizacja';
        if (supported && notify && latest.code > ignored && await store.pref('update_notified', 0) != latest.code) {
          try {
            if (await channel.invokeMethod<bool>('updateNotice', {'version': latest.version}) == true) {
              await store.setPref('update_notified', latest.code);
            }
          } catch (_) { /* banner is still shown in the app */ }
        }
      } else {
        status = 'Masz aktualną wersję.';
      }
    } on FormatException catch (e) { if (ios) { release = null; ready = false; try { await store.setPref('update_last_release', null); } catch (_) {} } status = e.message; }
    catch (_) { status = 'Nie udało się sprawdzić aktualizacji. Spróbuj ponownie po połączeniu z internetem.'; }
    finally { client.close(force: true); _client = null; checking = false; _changed(); }
  }

  Future<Directory> _folder() async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'pa_updates'));
    await dir.create(recursive: true); return dir;
  }
  Future<File> _file(AppRelease r) async => File(p.join((await _folder()).path, r.filename));
  Future<void> _wifiGuard() async {
    if (wifiOnly && await channel.invokeMethod<bool>('updateWifi') != true) {
      throw const FormatException('Pobieranie wstrzymane: połącz się z Wi-Fi.');
    }
  }
  Future<void> download() async {
    final r = release;
    if (r == null || busy || !supported) return;
    downloading = true; ready = false; progress = 0; _cancelled = false; status = 'Pobieranie…'; _changed();
    File? part; RandomAccessFile? sink;
    final client = _newClient(); _client = client;
    try {
      await _wifiGuard();
      final file = await _file(r);
      // Dedicated cache directory only. Never clean user data.
      await for (final old in (await _folder()).list()) {
        if (old is File && old.path != file.path) await old.delete();
      }
      if (await file.exists()) await file.delete();
      part = File('${file.path}.part');
      final response = await _request(client, r.url, downloadHosts);
      if (response.statusCode != 200) throw const FormatException('Pobieranie APK nie powiodło się.');
      if (response.contentLength >= 0 && response.contentLength != r.bytes) {
        throw const FormatException('Rozmiar APK nie zgadza się z wydaniem.');
      }
      sink = await part.open(mode: FileMode.write);
      var count = 0;
      var lastGuard = DateTime.now();
      await for (final chunk in response.timeout(const Duration(seconds: 25))) {
        if (_cancelled) throw const FormatException('Pobieranie anulowane.');
        if (DateTime.now().difference(lastGuard) >= const Duration(seconds: 1)) {
          await _wifiGuard(); lastGuard = DateTime.now();
        }
        count += chunk.length;
        if (count > r.bytes) throw const FormatException('Nieprawidłowy rozmiar APK.');
        await sink.writeFrom(chunk);
        if ((count / r.bytes - progress) >= .01) { progress = count / r.bytes; _changed(); }
      }
      await sink.flush(); await sink.close(); sink = null;
      if (_cancelled) throw const FormatException('Pobieranie anulowane.');
      await _wifiGuard();
      if (count != r.bytes || (await sha256.bind(part.openRead()).first).toString() != r.digest) {
        throw const FormatException('APK ma niezgodną sumę kontrolną. Plik odrzucono.');
      }
      if (_cancelled) throw const FormatException('Pobieranie anulowane.');
      await part.rename(file.path); part = null; ready = true; progress = 1;
      status = 'Pobrano. Gotowe do weryfikacji podpisu i instalacji.';
    } on FormatException catch (e) { status = e.message; }
    catch (_) { status = _cancelled ? 'Pobieranie anulowane.' : 'Pobieranie przerwane. Sprawdź internet i wolne miejsce.'; }
    finally {
      client.close(force: true); _client = null;
      try { await sink?.close(); if (part != null && await part.exists()) await part.delete(); } catch (_) {}
      downloading = false; _changed();
    }
  }
  void cancel() { if (downloading) { _cancelled = true; _client?.close(force: true); } }
  Future<void> install(Future<void> Function() makeBackup) async {
    final r = release;
    if (r == null || busy || !ready || !supported) return;
    installing = true; _changed();
    try {
      final file = await _file(r);
      if (!await file.exists() || await file.length() != r.bytes) {
        ready = false; throw const FormatException('Pakiet nie jest już w pamięci. Pobierz ponownie.');
      }
      if (await channel.invokeMethod<bool>('updateCanInstall') != true) {
        await channel.invokeMethod('updatePermission');
        status = 'Zezwól na instalowanie z tego źródła, wróć i ponownie wybierz Instaluj.';
        return;
      }
      status = 'Sprawdzanie podpisu i przygotowanie kopii…'; _changed();
      if (backup) await makeBackup();
      await channel.invokeMethod('updateInstall', {'filename': r.filename, 'code': r.code, 'version': r.version, 'digest': r.digest, 'bytes': r.bytes});
      status = 'Potwierdź instalację w oknie Androida. Nie odinstalowuj aplikacji.';
    } on FormatException catch (e) { status = e.message; }
    on PlatformException catch (e) { status = e.message ?? 'Android odrzucił pakiet.'; }
    catch (_) { status = 'Nie udało się przygotować aktualizacji lub kopii; instalacji nie rozpoczęto.'; }
    finally { installing = false; _changed(); }
  }
  @override void dispose() { _disposed = true; _cancelled = true; _client?.close(force: true); super.dispose(); }
}
