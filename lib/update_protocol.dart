/// The public release feed contains only application binaries and release notes.
const apkAssetName = 'PersonalAssistant.apk';
const maxApkBytes = 300 * 1024 * 1024;
final _repoPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}$');
final _tagPattern = RegExp(r'^v((?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5}))\+([1-9][0-9]{0,9})$');

String normalizeRepository(String input) {
  final repo = input.trim();
  if (repo.isEmpty) return '';
  if (!_repoPattern.hasMatch(repo) || ['.', '..'].contains(repo.split('/').last)) {
    throw const FormatException('Podaj nazwę publicznego repozytorium: właściciel/repozytorium.');
  }
  return repo;
}

class AppRelease {
  final String version, tag, digest, notes;
  final int code, bytes;
  final Uri url;
  const AppRelease(this.version, this.tag, this.code, this.bytes, this.digest, this.notes, this.url);
  String get filename => 'pa-$code-$digest.apk';
  String get label => '$version (kompilacja $code)';
  static AppRelease? parse(Object? raw, String repository, int installedCode) {
    if (raw is! Map || raw['draft'] != false || raw['prerelease'] != false) {
      throw const FormatException('To nie jest stabilne wydanie.');
    }
    final tag = raw['tag_name'];
    final match = tag is String ? _tagPattern.firstMatch(tag) : null;
    if (match == null) throw const FormatException('Niepoprawny znacznik wersji.');
    final code = int.parse(match.group(2)!);
    if (code > 2100000000) throw const FormatException('Niepoprawny numer kompilacji.');
    if (code <= installedCode) return null;
    final assets = raw['assets'];
    if (assets is! List) throw const FormatException('Brak pakietu APK.');
    final selected = assets.whereType<Map>().where((a) => a['name'] == apkAssetName).toList();
    if (selected.length != 1) throw const FormatException('Wydanie musi zawierać dokładnie jeden PersonalAssistant.apk.');
    final asset = selected.single, size = selected.single['size'], digest = selected.single['digest'];
    if (asset['state'] != 'uploaded' || size is! int || size <= 0 || size > maxApkBytes ||
        digest is! String || !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Brak poprawnej sumy SHA-256 lub rozmiaru APK. Pobieranie zablokowane.');
    }
    final url = Uri.tryParse(asset['browser_download_url']?.toString() ?? '');
    final parts = url?.pathSegments;
    if (url == null || !trustedHttps(url, {'github.com'}) || url.hasQuery || url.hasFragment ||
        parts == null || parts.length != 6 ||
        '${parts[0]}/${parts[1]}'.toLowerCase() != repository.toLowerCase() ||
        parts[2] != 'releases' || parts[3] != 'download' || parts[4] != tag || parts[5] != apkAssetName) {
      throw const FormatException('Adres APK nie należy do wybranego wydania.');
    }
    final body = raw['body'] is String ? raw['body'] as String : '';
    return AppRelease(match.group(1)!, tag as String, code, size, digest.substring(7),
        body.length > 8000 ? body.substring(0, 8000) : body, url);
  }
}

bool trustedHttps(Uri uri, Set<String> hosts) =>
    uri.scheme == 'https' && hosts.contains(uri.host.toLowerCase()) &&
    uri.userInfo.isEmpty && uri.port == 443;

const downloadHosts = {'github.com', 'release-assets.githubusercontent.com', 'objects.githubusercontent.com'};
