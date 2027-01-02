import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/update_protocol.dart';

Map<String,dynamic> fixture({String tag='v0.4.0+5', String repo='example/assistant'}) => {
  'draft':false, 'prerelease':false, 'tag_name':tag, 'body':'Zmiany',
  'assets':[<String,dynamic>{'name':apkAssetName,'state':'uploaded','size':2048,
    'digest':'sha256:${List.filled(64,'a').join()}',
    'browser_download_url':'https://github.com/$repo/releases/download/$tag/$apkAssetName'}]
};

void main(){
  test('release with higher build number',(){
    final r=AppRelease.parse(fixture(),'example/assistant',4)!;
    expect(r.version,'0.4.0'); expect(r.code,5); expect(r.bytes,2048);
    expect(r.filename,'pa-5-${List.filled(64,'a').join()}.apk');
  });
  test('no downgrade or same build',(){
    expect(AppRelease.parse(fixture(),'example/assistant',5),isNull);
    expect(AppRelease.parse(fixture(),'example/assistant',8),isNull);
  });
  test('reject malformed tags and prereleases',(){
    for(final tag in ['v0.4.0','v0.4.0+0','v0.4.0+5-beta','v0.4.0+2147483648']){
      expect(()=>AppRelease.parse(fixture(tag:tag),'example/assistant',4),throwsFormatException);
    }
    expect(()=>AppRelease.parse(fixture()..['prerelease']=true,'example/assistant',4),throwsFormatException);
  });
  test('missing digest and tampered link are rejected',(){
    for(final key in ['digest','browser_download_url','size']){
      final f=fixture(); (f['assets'] as List).first[key]=null;
      expect(()=>AppRelease.parse(f,'example/assistant',4),throwsFormatException);
    }
    expect(()=>AppRelease.parse(fixture(repo:'other/assistant'),'example/assistant',4),throwsFormatException);
  });
  test('repository and redirects use strict HTTPS allowlist',(){
    expect(normalizeRepository(' example/assistant '),'example/assistant');
    for(final r in ['https://github.com/example/assistant','example/..','../repo','a/b/c']){
      expect(()=>normalizeRepository(r),throwsFormatException);
    }
    for(final url in ['https://github.com.evil.test/x','http://github.com/x','https://github.com:444/x','https://user@github.com/x']){
      expect(trustedHttps(Uri.parse(url),downloadHosts),isFalse);
    }
    expect(trustedHttps(Uri.parse('https://release-assets.githubusercontent.com/a?token=x'),downloadHosts),isTrue);
  });
}
