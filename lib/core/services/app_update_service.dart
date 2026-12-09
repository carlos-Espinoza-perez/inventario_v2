import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../constants/app_constants.dart';
import '../services/app_logger.dart';

const _versionJsonUrl =
    'https://raw.githubusercontent.com/carlos-Espinoza-perez/inventario_v2/main/app_update/version.json';

enum UpdateType { noUpdate, optionalUpdate, requiredUpdate }

class AppUpdateInfo {
  final String versionName;
  final int versionCode;
  final int minRequiredVersionCode;
  final String apkUrl;
  final List<String> releaseNotes;
  final bool forceUpdate;
  final String publishedAt;

  /// SHA-256 del APK (hex). Sin él no se ofrece la actualización.
  final String sha256;

  const AppUpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.minRequiredVersionCode,
    required this.apkUrl,
    required this.releaseNotes,
    required this.forceUpdate,
    required this.publishedAt,
    required this.sha256,
  });

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    return AppUpdateInfo(
      versionName: json['versionName'] as String,
      versionCode: json['versionCode'] as int,
      minRequiredVersionCode: json['minRequiredVersionCode'] as int,
      apkUrl: json['apkUrl'] as String,
      releaseNotes: List<String>.from(json['releaseNotes'] as List),
      forceUpdate: json['forceUpdate'] as bool,
      publishedAt: json['publishedAt'] as String,
      sha256: (json['sha256'] as String? ?? '').trim().toLowerCase(),
    );
  }
}

class UpdateCheckResult {
  final UpdateType type;
  final AppUpdateInfo? info;

  const UpdateCheckResult({required this.type, this.info});

  static const noUpdate = UpdateCheckResult(type: UpdateType.noUpdate);
}

class AppUpdateService {
  /// El APK solo puede venir de los releases de este mismo repositorio, por
  /// https. Evita que un `version.json` alterado apunte a otro servidor.
  static bool isTrustedApkUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return false;
    if (uri.host != 'github.com') return false;
    return uri.path.startsWith(_releasePathPrefix) && uri.path.endsWith('.apk');
  }

  static final _releasePathPrefix = () {
    final path = Uri.parse(_versionJsonUrl).pathSegments; // owner, repo, ...
    return '/${path[0]}/${path[1]}/releases/download/';
  }();

  static final _sha256Re = RegExp(r'^[0-9a-f]{64}$');

  /// Una actualización es instalable solo con URL de confianza y hash válido.
  static bool isInstallable(AppUpdateInfo info) =>
      isTrustedApkUrl(info.apkUrl) && _sha256Re.hasMatch(info.sha256);

  Future<bool> _hasConnection() async {
    final results = await Connectivity().checkConnectivity();
    return !results.contains(ConnectivityResult.none);
  }

  Future<UpdateCheckResult> checkForUpdate() async {
    try {
      if (!AppConstants.updaterEnabled) return UpdateCheckResult.noUpdate;
      if (!await _hasConnection()) return UpdateCheckResult.noUpdate;

      final response = await http
          .get(Uri.parse(_versionJsonUrl))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) return UpdateCheckResult.noUpdate;

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final info = AppUpdateInfo.fromJson(json);
      if (!isInstallable(info)) {
        AppLogger.warn(
          '[AppUpdateService] Actualización ignorada: URL no confiable o sin hash SHA-256',
        );
        return UpdateCheckResult.noUpdate;
      }
      final packageInfo = await PackageInfo.fromPlatform();
      final localVersionCode = int.tryParse(packageInfo.buildNumber) ?? 0;

      if (localVersionCode >= info.versionCode) {
        return UpdateCheckResult.noUpdate;
      }

      final isRequired =
          info.forceUpdate || localVersionCode < info.minRequiredVersionCode;

      return UpdateCheckResult(
        type: isRequired
            ? UpdateType.requiredUpdate
            : UpdateType.optionalUpdate,
        info: info,
      );
    } catch (e, st) {
      AppLogger.warn(
        '[AppUpdateService] checkForUpdate falló silenciosamente',
        e,
        st,
      );
      return UpdateCheckResult.noUpdate;
    }
  }

  Stream<double> downloadApk(
    String apkUrl, {
    required String expectedSha256,
    required void Function(File file) onComplete,
    required void Function(String error) onError,
  }) async* {
    File? tempFile;
    try {
      if (!isTrustedApkUrl(apkUrl)) {
        onError('La dirección de descarga no es de confianza.');
        return;
      }
      final dir = await getTemporaryDirectory();
      tempFile = File('${dir.path}/update_pending.apk');

      final request = http.Request('GET', Uri.parse(apkUrl));
      final response = await request.send().timeout(
        const Duration(minutes: 10),
      );

      if (response.statusCode != 200) {
        onError(
          'No se pudo descargar el archivo (código ${response.statusCode}).',
        );
        return;
      }

      final totalBytes = response.contentLength ?? 0;
      var receivedBytes = 0;
      final sink = tempFile.openWrite();
      final digestSink = _DigestSink();
      final hasher = sha256.startChunkedConversion(digestSink);

      await for (final chunk in response.stream) {
        sink.add(chunk);
        hasher.add(chunk);
        receivedBytes += chunk.length;
        if (receivedBytes > _maxApkBytes) {
          throw const FormatException('APK demasiado grande');
        }
        if (totalBytes > 0) {
          yield receivedBytes / totalBytes;
        }
      }

      await sink.flush();
      await sink.close();
      hasher.close();

      if (digestSink.value.toString() != expectedSha256.toLowerCase()) {
        AppLogger.warn('[AppUpdateService] El hash del APK no coincide');
        await _cleanTempFile(tempFile);
        onError('El archivo descargado no es válido. No se instalará.');
        return;
      }
      yield 1.0;
      onComplete(tempFile);
    } catch (e, st) {
      AppLogger.error('[AppUpdateService] Error durante la descarga', e, st);
      await _cleanTempFile(tempFile);
      onError('Error de descarga. Verifica tu conexión e intenta de nuevo.');
    }
  }

  static const _maxApkBytes = 300 * 1024 * 1024;

  Future<String?> openInstaller(File apkFile) async {
    // Android 8+ requiere permiso explícito para instalar APKs de fuentes externas
    final status = await Permission.requestInstallPackages.status;
    if (!status.isGranted) {
      final requested = await Permission.requestInstallPackages.request();
      if (!requested.isGranted) {
        return 'NEEDS_PERMISSION';
      }
    }

    final result = await OpenFile.open(
      apkFile.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      AppLogger.warn('[AppUpdateService] openInstaller: ${result.message}');
      return result.message;
    }
    return null;
  }

  Future<void> cleanTempApk() async {
    final dir = await getTemporaryDirectory();
    await _cleanTempFile(File('${dir.path}/update_pending.apk'));
  }

  Future<void> _cleanTempFile(File? file) async {
    try {
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (e, st) {
      AppLogger.error('Error limpiando temp apk', e, st);
    }
  }
}

/// Recibe el resultado final del hash calculado por partes.
class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
