import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart' as app;

void main() {
  final release = <String,dynamic>{
    'tag_name':'v1.0.5',
    'assets':[
      {'name':'Localby.apk','state':'uploaded',
        'browser_download_url':'https://github.com/piousahuja-rgb/Localby/releases/download/v1.0.5/Localby.apk'}
    ],
  };
  test('GitHub offers 1.0.5 to 1.0.4 once', () {
    expect(app.localbyRelease(release,'1.0.4').download.toString(),
      'https://github.com/piousahuja-rgb/Localby/releases/latest/download/Localby.apk');
    expect(app.localbyRelease(release,'1.0.5').download,isNull);
    expect(app.localbyRelease({...release,'prerelease':true},'1.0.4').download,isNull);
  });
  test('Visible member does not enter nearby discovery', () {
    final data=app.memberFields(name:'Example Name', avatar:3, gender:'Female',
      showGender:true,bio:'Love badminton',profileCity:'Jind',visible:true);
    expect(app.memberProfileVisible(data),isTrue);
    expect(data['discoverable'],false);
    expect(data['gender'],'Female');
    expect(data['publicBio'],'Love badminton');
    expect(data['avatar'],3);
    expect(data['area'],'');
    expect(app.safePublicBio('Call 9876543210'),false);
  });
}
