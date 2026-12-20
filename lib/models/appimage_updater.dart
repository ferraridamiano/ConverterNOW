import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:converterpro/models/appimage_platform.dart';
import 'package:converterpro/models/http_client.dart';
import 'package:converterpro/models/settings.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pub_semver/pub_semver.dart';

const latestReleaseApiUrl =
    'https://api.github.com/repos/ferraridamiano/ConverterNOW/releases/latest';
const latestReleasePageUrl =
    'https://github.com/ferraridamiano/ConverterNOW/releases/latest';

final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

enum AppImageUpdateStatus {
  idle,
  checking,
  upToDate,
  updateAvailable,
  downloading,
  readyToRestart,
  error,
}

enum AppImageUpdateFailure {
  internetDisabled,
  network,
  noAsset,
  verification,
  notWritable,
  install,
}

class AppImageEnvironment {
  const AppImageEnvironment({this.appImagePath, this.architecture});

  final String? appImagePath;
  final String? architecture;
}

class AppImageRelease {
  const AppImageRelease({
    required this.version,
    required this.tagName,
    required this.releaseNotes,
    required this.releasePageUri,
    required this.assetName,
    required this.downloadUri,
    required this.sizeBytes,
    required this.checksumUri,
    required this.sha256,
  });

  final Version version;
  final String tagName;
  final String releaseNotes;
  final Uri releasePageUri;
  final String assetName;
  final Uri downloadUri;
  final int sizeBytes;
  final Uri? checksumUri;
  final String? sha256;
}

class AppImageUpdateState {
  const AppImageUpdateState({
    this.status = AppImageUpdateStatus.idle,
    this.release,
    this.progress,
    this.failure,
  });

  final AppImageUpdateStatus status;
  final AppImageRelease? release;
  final double? progress;
  final AppImageUpdateFailure? failure;
}

final appImageEnvironmentProvider = Provider<AppImageEnvironment>(
  (ref) => AppImageEnvironment(
    appImagePath: getAppImagePath(),
    architecture: getAppImageArchitecture(),
  ),
);

final appImageHttpClientProvider = Provider<http.Client Function()>(
  (ref) => createHttpClient,
);

final appVersionProvider = FutureProvider<Version>((ref) async {
  final packageInfo = await PackageInfo.fromPlatform();
  return Version.parse(packageInfo.version);
});

/// Parses the GitHub API response for the latest release and selects the
/// asset matching [architecture]. Returns null if the release is malformed or
/// has no compatible asset.
AppImageRelease? parseRelease(Map<String, dynamic> json, String architecture) {
  final tagName = json['tag_name'];
  if (tagName is! String) return null;

  final Version version;
  try {
    version = Version.parse(
      tagName.startsWith('v') ? tagName.substring(1) : tagName,
    );
  } on FormatException {
    return null;
  }

  final assets = json['assets'];
  if (assets is! List) return null;

  final assetName = 'converternow-$architecture.AppImage';
  final checksumName = '$assetName.sha256';
  Map<String, dynamic>? asset;
  Map<String, dynamic>? checksumAsset;
  for (final item in assets) {
    if (item is! Map) continue;
    final map = Map<String, dynamic>.from(item);
    if (map['name'] == assetName) asset = map;
    if (map['name'] == checksumName) checksumAsset = map;
  }
  if (asset == null) return null;

  final downloadUrl = asset['browser_download_url'];
  if (downloadUrl is! String) return null;

  final checksumUrl = checksumAsset?['browser_download_url'];
  final rawDigest = asset['digest'];
  String? sha256;
  if (rawDigest is String && rawDigest.startsWith('sha256:')) {
    final candidate = rawDigest.substring('sha256:'.length).toLowerCase();
    if (_sha256Pattern.hasMatch(candidate)) sha256 = candidate;
  }

  final releasePageUrl = json['html_url'];
  final releaseNotes = json['body'];

  return AppImageRelease(
    version: version,
    tagName: tagName,
    releaseNotes: releaseNotes is String ? releaseNotes : '',
    releasePageUri: Uri.parse(
      releasePageUrl is String ? releasePageUrl : latestReleasePageUrl,
    ),
    assetName: assetName,
    downloadUri: Uri.parse(downloadUrl),
    sizeBytes: asset['size'] is int ? asset['size'] as int : 0,
    checksumUri: checksumUrl is String ? Uri.parse(checksumUrl) : null,
    sha256: sha256,
  );
}

String parseSha256File(String content) {
  final trimmed = content.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('Empty checksum file');
  }
  final hash = trimmed.split(RegExp(r'\s+')).first.toLowerCase();
  if (!_sha256Pattern.hasMatch(hash)) {
    throw const FormatException('Invalid checksum file');
  }
  return hash;
}

Future<String> computeFileSha256(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}

/// Atomically replaces [appImagePath] with [downloadedFile], keeping a `.old`
/// backup of the previous file. Symbolic links are resolved so that the real
/// AppImage is replaced.
Future<void> installAppImageUpdate({
  required String appImagePath,
  required File downloadedFile,
}) async {
  final resolvedPath = await File(appImagePath).resolveSymbolicLinks();
  final target = File(resolvedPath);
  final stat = await target.stat();
  final mode = (stat.mode & 0x1FF).toRadixString(8).padLeft(3, '0');
  final chmodResult = await Process.run('chmod', [mode, downloadedFile.path]);
  if (chmodResult.exitCode != 0) {
    throw FileSystemException('chmod failed', downloadedFile.path);
  }

  final backup = File('$resolvedPath.old');
  if (await backup.exists()) await backup.delete();

  await target.rename(backup.path);
  try {
    await downloadedFile.rename(target.path);
  } catch (_) {
    if (await backup.exists() && !await target.exists()) {
      await backup.rename(target.path);
    }
    rethrow;
  }
}

class _UpdateFailure implements Exception {
  const _UpdateFailure(this.failure);

  final AppImageUpdateFailure failure;
}

class _UpdateCancelled implements Exception {
  const _UpdateCancelled();
}

class AppImageUpdater extends Notifier<AppImageUpdateState> {
  bool _cancelRequested = false;
  http.Client? _activeClient;

  @override
  AppImageUpdateState build() => const AppImageUpdateState();

  Future<void> checkForUpdates() async {
    final currentStatus = state.status;
    if (currentStatus == AppImageUpdateStatus.checking ||
        currentStatus == AppImageUpdateStatus.downloading) {
      return;
    }

    final environment = ref.read(appImageEnvironmentProvider);
    if (environment.appImagePath == null || environment.architecture == null) {
      return;
    }

    state = const AppImageUpdateState(status: AppImageUpdateStatus.checking);

    final revokeInternet =
        await ref.read(revokeInternetProvider.future) ?? false;
    if (revokeInternet) {
      state = const AppImageUpdateState(
        status: AppImageUpdateStatus.error,
        failure: AppImageUpdateFailure.internetDisabled,
      );
      return;
    }

    http.Client? client;
    try {
      final currentVersion = await ref.read(appVersionProvider.future);
      client = ref.read(appImageHttpClientProvider)();
      final response = await client.get(
        Uri.parse(latestReleaseApiUrl),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          'User-Agent': 'Converter NOW',
        },
      );
      if (response.statusCode != 200) {
        throw const _UpdateFailure(AppImageUpdateFailure.network);
      }
      final json = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      final release = parseRelease(json, environment.architecture!);
      if (release == null) {
        throw const _UpdateFailure(AppImageUpdateFailure.noAsset);
      }
      if (release.version.compareTo(currentVersion) <= 0) {
        state = const AppImageUpdateState(
          status: AppImageUpdateStatus.upToDate,
        );
      } else {
        state = AppImageUpdateState(
          status: AppImageUpdateStatus.updateAvailable,
          release: release,
        );
      }
    } on _UpdateFailure catch (e) {
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.error,
        failure: e.failure,
      );
    } catch (_) {
      state = const AppImageUpdateState(
        status: AppImageUpdateStatus.error,
        failure: AppImageUpdateFailure.network,
      );
    } finally {
      client?.close();
    }
  }

  Future<void> downloadAndInstall() async {
    final release = state.release;
    final environment = ref.read(appImageEnvironmentProvider);
    final appImagePath = environment.appImagePath;
    if (release == null || appImagePath == null) return;
    if (state.status == AppImageUpdateStatus.downloading) return;

    _cancelRequested = false;
    state = AppImageUpdateState(
      status: AppImageUpdateStatus.downloading,
      release: release,
      progress: 0,
    );

    File? tempFile;
    IOSink? sink;
    http.Client? client;
    try {
      tempFile = await _prepareTempFile(appImagePath);
      client = ref.read(appImageHttpClientProvider)();
      _activeClient = client;
      sink = tempFile.openWrite();

      try {
        await _downloadRelease(client: client, release: release, sink: sink);
      } on _UpdateCancelled {
        rethrow;
      } on _UpdateFailure {
        rethrow;
      } catch (_) {
        if (_cancelRequested) throw const _UpdateCancelled();
        throw const _UpdateFailure(AppImageUpdateFailure.network);
      }

      await sink.flush();
      await sink.close();
      sink = null;
      client.close();
      client = null;
      _activeClient = null;

      if (_cancelRequested) throw const _UpdateCancelled();

      final expectedSha256 = await _resolveChecksum(release);
      if (_cancelRequested) throw const _UpdateCancelled();
      final actualSha256 = await computeFileSha256(tempFile);
      if (actualSha256 != expectedSha256) {
        throw const _UpdateFailure(AppImageUpdateFailure.verification);
      }

      try {
        await installAppImageUpdate(
          appImagePath: appImagePath,
          downloadedFile: tempFile,
        );
      } catch (_) {
        throw const _UpdateFailure(AppImageUpdateFailure.install);
      }
      tempFile = null;
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.readyToRestart,
        release: release,
      );
    } on _UpdateCancelled {
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.updateAvailable,
        release: release,
      );
    } on _UpdateFailure catch (e) {
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.error,
        release: release,
        failure: e.failure,
      );
    } on FileSystemException {
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.error,
        release: release,
        failure: AppImageUpdateFailure.install,
      );
    } catch (_) {
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.error,
        release: release,
        failure: _cancelRequested
            ? AppImageUpdateFailure.install
            : AppImageUpdateFailure.network,
      );
    } finally {
      _activeClient = null;
      client?.close();
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  void cancelDownload() {
    if (state.status != AppImageUpdateStatus.downloading) return;
    _cancelRequested = true;
    _activeClient?.close();
    _activeClient = null;
  }

  Future<void> restart() async {
    final appImagePath = ref.read(appImageEnvironmentProvider).appImagePath;
    if (appImagePath == null) return;
    final resolvedPath = await File(appImagePath).resolveSymbolicLinks();
    await Process.start(
      resolvedPath,
      const [],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }

  Future<File> _prepareTempFile(String appImagePath) async {
    try {
      final resolvedPath = await File(appImagePath).resolveSymbolicLinks();
      final tempFile = File('$resolvedPath.download');
      final handle = await tempFile.open(mode: FileMode.write);
      await handle.close();
      return tempFile;
    } on FileSystemException {
      throw const _UpdateFailure(AppImageUpdateFailure.notWritable);
    }
  }

  Future<void> _downloadRelease({
    required http.Client client,
    required AppImageRelease release,
    required IOSink sink,
  }) async {
    final response = await client.send(
      http.Request('GET', release.downloadUri),
    );
    if (response.statusCode != 200) {
      throw const _UpdateFailure(AppImageUpdateFailure.network);
    }
    final total = response.contentLength ?? release.sizeBytes;
    var received = 0;
    await for (final chunk in response.stream) {
      if (_cancelRequested) throw const _UpdateCancelled();
      sink.add(chunk);
      received += chunk.length;
      state = AppImageUpdateState(
        status: AppImageUpdateStatus.downloading,
        release: release,
        progress: total > 0 ? (received / total).clamp(0.0, 1.0) : null,
      );
    }
  }

  Future<String> _resolveChecksum(AppImageRelease release) async {
    if (release.sha256 != null) return release.sha256!;
    final checksumUri = release.checksumUri;
    if (checksumUri == null) {
      throw const _UpdateFailure(AppImageUpdateFailure.verification);
    }

    http.Client? client;
    try {
      client = ref.read(appImageHttpClientProvider)();
      _activeClient = client;
      final response = await client.get(checksumUri);
      if (response.statusCode != 200) {
        throw const _UpdateFailure(AppImageUpdateFailure.network);
      }
      return parseSha256File(response.body);
    } on _UpdateFailure {
      rethrow;
    } on FormatException {
      throw const _UpdateFailure(AppImageUpdateFailure.verification);
    } catch (_) {
      if (_cancelRequested) throw const _UpdateCancelled();
      throw const _UpdateFailure(AppImageUpdateFailure.network);
    } finally {
      client?.close();
      _activeClient = null;
    }
  }
}

final appImageUpdaterProvider =
    NotifierProvider<AppImageUpdater, AppImageUpdateState>(AppImageUpdater.new);
