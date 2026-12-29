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
  });
}
