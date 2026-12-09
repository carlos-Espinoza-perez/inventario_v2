import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/services/app_update_service.dart';

AppUpdateInfo info({String? url, String sha = ''}) => AppUpdateInfo.fromJson({
  'versionName': '1.0.9',
  'versionCode': 9,
  'minRequiredVersionCode': 1,
  'apkUrl': url ?? '',
  'releaseNotes': <String>[],
  'forceUpdate': false,
  'publishedAt': '2026-12-01',
  'sha256': sha,
});

void main() {
  final okSha = 'a' * 64;
  group('URL de confianza', () {
    test('acepta un APK de los releases del repo por https', () {
      expect(
        AppUpdateService.isTrustedApkUrl(
          'https://github.com/carlos-Espinoza-perez/inventario_v2/releases/download/v1.0.9/app.apk',
        ),
        isTrue,
      );
    });
    test('rechaza http, otros hosts y otros repos', () {
      for (final u in [
        'http://github.com/carlos-Espinoza-perez/inventario_v2/releases/download/v1/app.apk',
        'https://evil.example.com/carlos-Espinoza-perez/inventario_v2/releases/download/v1/app.apk',
        'https://github.com/otro/repo/releases/download/v1/app.apk',
        'https://github.com/carlos-Espinoza-perez/inventario_v2/releases/download/v1/app.exe',
        'no es una url',
      ]) {
        expect(AppUpdateService.isTrustedApkUrl(u), isFalse, reason: u);
      }
    });
  });

  test('sin hash válido no se puede instalar', () {
    const good =
        'https://github.com/carlos-Espinoza-perez/inventario_v2/releases/download/v1/a.apk';
    expect(AppUpdateService.isInstallable(info(url: good, sha: okSha)), isTrue);
    expect(AppUpdateService.isInstallable(info(url: good)), isFalse);
    expect(
      AppUpdateService.isInstallable(info(url: good, sha: 'xyz')),
      isFalse,
    );
  });
}
