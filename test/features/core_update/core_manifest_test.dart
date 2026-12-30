import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/core_update/model/core_manifest.dart';
import 'package:hiddify/hiddifycore/core_interface/core_channel_paths.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CoreManifest', () {
    const sample = '''
    {
      "channel": "beta",
      "core_version": "0.1.0",
      "singbox_version": "1.15.0-beta.7",
      "commit": "abc1234",
      "published_at": "2026-12-29T14:00:00Z",
      "assets": {
        "windows-amd64": {
          "filename": "hiddify-lib-windows-amd64.tar.gz",
          "url": "https://example.com/win.tar.gz",
          "sha256": "ABCDEF",
          "size": 12345
        },
        "linux-amd64": {
          "filename": "hiddify-lib-linux-amd64.tar.gz",
          "url": "https://example.com/linux.tar.gz",
          "sha256": "123456",
          "size": 23456
        }
      }
    }
    ''';

    test('parses JSON manifest and normalizes sha256 to lowercase', () {
      final manifest = CoreManifest.parse(sample);
      expect(manifest.channel, CoreChannel.beta);
      expect(manifest.singboxVersion, '1.15.0-beta.7');
      expect(manifest.commit, 'abc1234');
      expect(manifest.assetForCurrentPlatform(isWindows: true, isLinux: false, isAndroid: false)?.sha256, 'abcdef');
      expect(manifest.assetForCurrentPlatform(isWindows: false, isLinux: true, isAndroid: false)?.filename,
          'hiddify-lib-linux-amd64.tar.gz');
      expect(manifest.assetForCurrentPlatform(isWindows: false, isLinux: false, isAndroid: true), isNull);
    });

    test('builds dual-channel manifest URLs pointing at fork releases', () {
      expect(
        CoreChannel.stable.manifestUrl,
        'https://github.com/duanyunlun/hiddify-core/releases/download/core-stable/core-manifest.json',
      );
      expect(
        CoreChannel.beta.manifestUrl,
        'https://github.com/duanyunlun/hiddify-core/releases/download/core-beta/core-manifest.json',
      );
    });

    test('computes deterministic SHA-256 hex', () {
      expect(sha256Hex('hello'.codeUnits), '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824');
    });
  });

  group('CoreChannelPaths', () {
    late Directory temp;

    setUp(() => temp = Directory.systemTemp.createTempSync('core_channel_paths_test'));
    tearDown(() => temp.deleteSync(recursive: true));

    test('defaults active channel to stable and persists beta', () async {
      expect(CoreChannelPaths.readActiveChannel(temp.path), 'stable');
      await CoreChannelPaths.writeActiveChannel(temp.path, 'beta');
      expect(CoreChannelPaths.readActiveChannel(temp.path), 'beta');
    });

    test('resolves downloaded engine and CLI executables only when present', () async {
      expect(CoreChannelPaths.resolveEngineExecutable(temp.path, isWindows: true, isLinux: false), isNull);
      expect(CoreChannelPaths.resolveCliExecutable(temp.path, isWindows: false, isLinux: true), isNull);

      final winDir = CoreChannelPaths.channelDir(temp.path, 'stable');
      await winDir.create(recursive: true);
      final winEngine = File(p.join(winDir.path, 'HiddifyCoreEngine.exe'))..writeAsStringSync('stub');
      final winCli = File(p.join(winDir.path, 'HiddifyCore.exe'))..writeAsStringSync('stub');

      expect(CoreChannelPaths.resolveEngineExecutable(temp.path, isWindows: true, isLinux: false), winEngine.path);
      expect(CoreChannelPaths.resolveCliExecutable(temp.path, isWindows: true, isLinux: false), winCli.path);
    });

    test('resolves bundled dual cores and lets downloaded override take precedence', () {
      final workDir = Directory(p.join(temp.path, 'work'))..createSync(recursive: true);
      final appDir = Directory(p.join(temp.path, 'app'))..createSync(recursive: true);

      // Bundled root stable + bundled cores/beta
      final rootStableEngine = File(p.join(appDir.path, 'HiddifyCoreEngine.exe'))..writeAsStringSync('stable-bundled');
      final rootStableCli = File(p.join(appDir.path, 'HiddifyCore.exe'))..writeAsStringSync('stable-cli');
      final betaBundledDir = CoreChannelPaths.bundledChannelDir(appDir.path, 'beta')..createSync(recursive: true);
      final betaBundledEngine = File(p.join(betaBundledDir.path, 'HiddifyCoreEngine.exe'))
        ..writeAsStringSync('beta-bundled');
      final betaBundledCli = File(p.join(betaBundledDir.path, 'HiddifyCore.exe'))..writeAsStringSync('beta-cli');

      expect(
        CoreChannelPaths.resolveEngineExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'stable',
          isWindows: true,
          isLinux: false,
        ),
        rootStableEngine.path,
      );
      expect(
        CoreChannelPaths.resolveCliExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'stable',
          isWindows: true,
          isLinux: false,
        ),
        rootStableCli.path,
      );
      expect(
        CoreChannelPaths.resolveEngineExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'beta',
          isWindows: true,
          isLinux: false,
        ),
        betaBundledEngine.path,
      );
      expect(
        CoreChannelPaths.resolveCliExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'beta',
          isWindows: true,
          isLinux: false,
        ),
        betaBundledCli.path,
      );
      expect(
        CoreChannelPaths.hasLocalCore(
          workDir.path,
          appDir: appDir.path,
          channel: 'stable',
          isWindows: true,
          isLinux: false,
        ),
        isTrue,
      );
      expect(
        CoreChannelPaths.hasLocalCore(
          workDir.path,
          appDir: appDir.path,
          channel: 'beta',
          isWindows: true,
          isLinux: false,
        ),
        isTrue,
      );
      expect(
        CoreChannelPaths.hasDownloadedOverride(workDir.path, channel: 'beta', isWindows: true, isLinux: false),
        isFalse,
      );

      // Downloaded beta overrides bundled beta
      final betaDownloadedDir = CoreChannelPaths.channelDir(workDir.path, 'beta')..createSync(recursive: true);
      final betaDownloadedEngine = File(p.join(betaDownloadedDir.path, 'HiddifyCoreEngine.exe'))
        ..writeAsStringSync('beta-downloaded');
      final betaDownloadedCli = File(p.join(betaDownloadedDir.path, 'HiddifyCore.exe'))
        ..writeAsStringSync('beta-downloaded-cli');

      expect(
        CoreChannelPaths.hasDownloadedOverride(workDir.path, channel: 'beta', isWindows: true, isLinux: false),
        isTrue,
      );
      expect(
        CoreChannelPaths.resolveEngineExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'beta',
          isWindows: true,
          isLinux: false,
        ),
        betaDownloadedEngine.path,
      );
      expect(
        CoreChannelPaths.resolveCliExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'beta',
          isWindows: true,
          isLinux: false,
        ),
        betaDownloadedCli.path,
      );

      // Removing downloaded override falls back cleanly to bundled beta
      betaDownloadedDir.deleteSync(recursive: true);
      expect(
        CoreChannelPaths.hasDownloadedOverride(workDir.path, channel: 'beta', isWindows: true, isLinux: false),
        isFalse,
      );
      expect(
        CoreChannelPaths.resolveEngineExecutable(
          workDir.path,
          appDir: appDir.path,
          channel: 'beta',
          isWindows: true,
          isLinux: false,
        ),
        betaBundledEngine.path,
      );
    });
  });

  group('CoreVersionComparison', () {
    CoreManifest manifest(CoreChannel channel, String singboxVersion) => CoreManifest(
      channel: channel,
      coreVersion: '0.1.0',
      singboxVersion: singboxVersion,
      commit: 'abc1234',
      publishedAt: '2026-12-29T14:00:00Z',
      assets: const {},
    );

    test('extracts sing-box version from core version strings', () {
      expect(extractSingboxVersion('0.1.0 (sing-box 1.14.12)'), '1.14.12');
      expect(extractSingboxVersion('dev (sing-box v1.15.0-beta.7)'), '1.15.0-beta.7');
      expect(extractSingboxVersion('1.14.12'), '1.14.12');
      expect(extractSingboxVersion(''), isNull);
      expect(extractSingboxVersion('unknown'), isNull);
      expect(extractSingboxVersion(null), isNull);
    });

    test('compares remote manifest against installed override or bundled core', () {
      expect(
        isCoreUpToDate(
          remote: manifest(CoreChannel.stable, '1.14.12'),
          installed: null,
          runningCoreVersion: '0.1.0 (sing-box 1.14.12)',
        ),
        isTrue,
      );
      expect(
        isCoreUpToDate(
          remote: manifest(CoreChannel.beta, '1.15.0-beta.7'),
          installed: null,
          runningCoreVersion: '0.1.0 (sing-box 1.14.12)',
        ),
        isFalse,
      );
      expect(
        isCoreUpToDate(
          remote: manifest(CoreChannel.stable, '1.14.13'),
          installed: null,
          runningCoreVersion: '0.1.0 (sing-box 1.14.12)',
        ),
        isFalse,
      );
      expect(
        isCoreUpToDate(
          remote: manifest(CoreChannel.stable, '1.14.12'),
          installed: manifest(CoreChannel.stable, '1.14.12'),
        ),
        isTrue,
      );
      expect(
        isCoreUpToDate(
          remote: manifest(CoreChannel.beta, '1.14.12'),
          installed: manifest(CoreChannel.stable, '1.14.12'),
        ),
        isFalse,
      );
      expect(
        isCoreUpToDate(
          remote: null,
          installed: manifest(CoreChannel.stable, '1.14.12'),
        ),
        isFalse,
      );
    });
  });
}
