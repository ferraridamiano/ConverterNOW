import 'dart:convert';
import 'dart:io';

import 'package:converterpro/models/appimage_updater.dart';
import 'package:converterpro/models/settings.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pub_semver/pub_semver.dart';

class _FakeRevokeInternet extends SettingsNotifier<bool> {
  _FakeRevokeInternet() : super(revokeInternetSetting);

  @override
  Future<bool> build() async => false;
}

Map<String, dynamic> _releaseJson({String tag = 'v4.8.0'}) => {
  'tag_name': tag,
  'body': 'Release notes',
  'html_url':
      'https://github.com/ferraridamiano/ConverterNOW/releases/tag/$tag',
  'assets': [
    {
      'name': 'converternow-x86_64.AppImage',
      'browser_download_url':
          'https://example.com/converternow-x86_64.AppImage',
      'size': 1234,
      'digest': 'sha256:${'a' * 64}',
    },
    {
      'name': 'converternow-x86_64.AppImage.sha256',
      'browser_download_url':
          'https://example.com/converternow-x86_64.AppImage.sha256',
      'size': 80,
    },
    {
      'name': 'converternow-aarch64.AppImage',
      'browser_download_url':
          'https://example.com/converternow-aarch64.AppImage',
      'size': 1234,
    },
  ],
};

void main() {
  group('parseRelease', () {
    test('selects the asset for the given architecture', () {
      final release = parseRelease(_releaseJson(), 'x86_64');

      expect(release, isNotNull);
      expect(release!.version, Version.parse('4.8.0'));
      expect(release.assetName, 'converternow-x86_64.AppImage');
      expect(
        release.downloadUri.toString(),
        'https://example.com/converternow-x86_64.AppImage',
      );
      expect(
        release.checksumUri.toString(),
        'https://example.com/converternow-x86_64.AppImage.sha256',
      );
      expect(release.sha256, 'a' * 64);
      expect(release.releaseNotes, 'Release notes');
      expect(release.sizeBytes, 1234);
    });

    test('returns null when there is no asset for the architecture', () {
      final json = _releaseJson();
      (json['assets'] as List).removeWhere(
        (asset) => (asset as Map)['name'] == 'converternow-x86_64.AppImage',
      );
      expect(parseRelease(json, 'x86_64'), isNull);
    });

    test('returns null for an invalid tag', () {
      expect(parseRelease(_releaseJson(tag: 'invalid'), 'x86_64'), isNull);
    });
  });

  group('parseSha256File', () {
    test('parses sha256sum output', () {
      final hash = 'b' * 64;
      expect(parseSha256File('$hash  converternow-x86_64.AppImage\n'), hash);
    });

    test('rejects invalid content', () {
      expect(() => parseSha256File('not-a-hash'), throwsFormatException);
      expect(() => parseSha256File(''), throwsFormatException);
    });
  });

  test('computeFileSha256 hashes file contents', () async {
    final directory = await Directory.systemTemp.createTemp(
      'converternow_sha_test',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/data')..writeAsStringSync('abc');

    expect(
      await computeFileSha256(file),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  group('installAppImageUpdate', () {
    test('replaces the AppImage and keeps a backup', () async {
      final directory = await Directory.systemTemp.createTemp(
        'converternow_install_test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final target = File('${directory.path}/converternow.AppImage')
        ..writeAsStringSync('old');
      await Process.run('chmod', ['755', target.path]);
      final downloaded = File('${target.path}.download')
        ..writeAsStringSync('new');

      await installAppImageUpdate(
        appImagePath: target.path,
        downloadedFile: downloaded,
      );

      expect(target.readAsStringSync(), 'new');
      expect(File('${target.path}.old').readAsStringSync(), 'old');
      expect(await target.stat().then((stat) => stat.mode & 0x1FF), 0x1ED);
      expect(await downloaded.exists(), isFalse);
    });

    test('replaces the target of a symbolic link', () async {
      final directory = await Directory.systemTemp.createTemp(
        'converternow_symlink_test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final target = File('${directory.path}/converternow.AppImage')
        ..writeAsStringSync('old');
      final link = Link('${directory.path}/link.AppImage')
        ..createSync(target.path);
      final downloaded = File('${target.path}.download')
        ..writeAsStringSync('new');

      await installAppImageUpdate(
        appImagePath: link.path,
        downloadedFile: downloaded,
      );

      expect(target.readAsStringSync(), 'new');
      expect(link.existsSync(), isTrue);
      expect(link.targetSync(), target.path);
    });
  });

  test('checks and installs an AppImage update', () async {
    final directory = await Directory.systemTemp.createTemp(
      'converternow_updater_test',
    );
    addTearDown(() => directory.delete(recursive: true));
    final appImage = File('${directory.path}/converternow.AppImage')
      ..writeAsStringSync('old');
    await Process.run('chmod', ['755', appImage.path]);

    final newBytes = utf8.encode('new appimage');
    final newHash = sha256.convert(newBytes).toString();
    final releaseJson = _releaseJson();
    (releaseJson['assets'] as List)[0]['digest'] = 'sha256:$newHash';
    final encodedRelease = jsonEncode(releaseJson);

    http.Client createClient() => MockClient((request) async {
      if (request.url.toString() == latestReleaseApiUrl) {
        return http.Response(encodedRelease, 200);
      }
      if (request.url.toString() ==
          'https://example.com/converternow-x86_64.AppImage.sha256') {
        return http.Response('$newHash  converternow-x86_64.AppImage\n', 200);
      }
      if (request.url.toString() ==
          'https://example.com/converternow-x86_64.AppImage') {
        return http.Response.bytes(newBytes, 200);
      }
      return http.Response('not found', 404);
    });

    final container = ProviderContainer(
      overrides: [
        appImageEnvironmentProvider.overrideWith(
          (ref) => AppImageEnvironment(
            appImagePath: appImage.path,
            architecture: 'x86_64',
          ),
        ),
        appImageHttpClientProvider.overrideWith((ref) => createClient),
        appVersionProvider.overrideWith((ref) async => Version.parse('4.7.1')),
        revokeInternetProvider.overrideWith(_FakeRevokeInternet.new),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(appImageUpdaterProvider.notifier);
    await notifier.checkForUpdates();
    expect(
      container.read(appImageUpdaterProvider).status,
      AppImageUpdateStatus.updateAvailable,
    );

    await notifier.downloadAndInstall();
    expect(
      container.read(appImageUpdaterProvider).status,
      AppImageUpdateStatus.readyToRestart,
    );
    expect(appImage.readAsStringSync(), 'new appimage');
  });
}
