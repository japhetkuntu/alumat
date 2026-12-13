import 'package:alumunion_app/app/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dev mode is only for a server on this machine or the local network', () {
    for (final url in [
      'http://localhost:5200/api/v1/',
      'http://127.0.0.1:5200/api/v1/',
      'http://10.0.2.2:5200/api/v1/', // the Android emulator's way to this machine
      'http://192.168.1.20:5200/api/v1/',
      'http://172.20.0.3:5200/api/v1/',
      'http://joes-mac.local:5200/api/v1/',
    ]) {
      expect(AppConfig.isLocalAddress(url), isTrue, reason: url);
    }
    for (final url in [
      'https://alumunion.com/api/v1/',
      'https://umat.alumunion.com/api/v1/',
      'https://172.32.0.1/api/v1/',
      'https://8.8.8.8/api/v1/',
    ]) {
      expect(AppConfig.isLocalAddress(url), isFalse, reason: url);
    }
  });

  test('the live setup reaches each community at its own address', () {
    const live = AppConfig(environment: AppEnvironment.prod, platformDomain: 'alumunion.com');
    expect(live.usesSlugHeader, isFalse);
    expect(live.platformApiBaseUrl, 'https://alumunion.com/api/v1/');
    expect(live.institutionApiBaseUrl('umat'), 'https://umat.alumunion.com/api/v1/');
  });
}
