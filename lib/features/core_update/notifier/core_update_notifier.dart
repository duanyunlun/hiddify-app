import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:hiddify/core/directories/directories_provider.dart';
import 'package:hiddify/core/http_client/http_client_provider.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/features/about/widget/build_versions.dart';
import 'package:hiddify/features/connection/data/connection_data_providers.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/core_update/model/core_manifest.dart';
import 'package:hiddify/hiddifycore/core_interface/core_channel_paths.dart';
import 'package:hiddify/hiddifycore/core_interface/core_interface_desktop.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hiddify/utils/platform_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart' as p;

class CoreUpdateState {
  const CoreUpdateState({
    required this.channel,
    this.installedManifest,
    this.remoteManifest,
    this.checking = false,
    this.downloading = false,
    this.progress,
    this.error,
    this.androidReleaseUrl,
    this.androidReleaseTag,
  });

  final CoreChannel channel;
  final CoreManifest? installedManifest;
  final CoreManifest? remoteManifest;
  final bool checking;
  final bool downloading;
  final double? progress;
  final String? error;
  final String? androidReleaseUrl;
  final String? androidReleaseTag;

  CoreUpdateState copyWith({
    CoreChannel? channel,
    CoreManifest? installedManifest,
    bool clearInstalled = false,
    CoreManifest? remoteManifest,
    bool clearRemote = false,
    bool? checking,
    bool? downloading,
    double? progress,
    bool clearProgress = false,
    String? error,
    bool clearError = false,
    String? androidReleaseUrl,
    String? androidReleaseTag,
    bool clearAndroidRelease = false,
  }) => CoreUpdateState(
    channel: channel ?? this.channel,
    installedManifest: clearInstalled ? null : (installedManifest ?? this.installedManifest),
    remoteManifest: clearRemote ? null : (remoteManifest ?? this.remoteManifest),
    checking: checking ?? this.checking,
    downloading: downloading ?? this.downloading,
    progress: clearProgress ? null : (progress ?? this.progress),
    error: clearError ? null : (error ?? this.error),
    androidReleaseUrl: clearAndroidRelease ? null : (androidReleaseUrl ?? this.androidReleaseUrl),
    androidReleaseTag: clearAndroidRelease ? null : (androidReleaseTag ?? this.androidReleaseTag),
  );
}

final coreUpdateNotifierProvider = NotifierProvider<CoreUpdateNotifier, CoreUpdateState>(CoreUpdateNotifier.new);

class CoreUpdateNotifier extends Notifier<CoreUpdateState> {
  static const _appReleasesApi = 'https://api.github.com/repos/duanyunlun/hiddify-app/releases';

  @override
  CoreUpdateState build() {
    final channel = CoreChannel.fromName(ref.read(Preferences.coreChannel));
    final installed = _readInstalledManifest(channel);
    return CoreUpdateState(channel: channel, installedManifest: installed);
  }

  String get _workingDir => ref.read(appDirectoriesProvider).requireValue.workingDir.path;

  CoreManifest? _readInstalledManifest(CoreChannel channel) {
    try {
      final f = CoreChannelPaths.manifestFile(_workingDir, channel.name);
      if (!f.existsSync()) return null;
      return CoreManifest.parse(f.readAsStringSync());
    } catch (_) {
      return null;
    }
  }

  Future<String> _fetchText(String url) async {
    final ua = ref.read(httpClientProvider).userAgent;
    try {
      final resp = await ref
          .read(hiddifyCoreServiceProvider)
          .fetchUrl(url, userAgent: ua, timeout: const Duration(seconds: 25));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        return utf8.decode(resp.body);
      }
    } catch (_) {
      // Fallback to direct Dio when core is unavailable.
    }
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 25)));
    final resp = await dio.get<String>(url, options: Options(headers: {'User-Agent': ua}));
    if (resp.statusCode == 200 && resp.data != null) return resp.data!;
    throw HttpException('HTTP ${resp.statusCode} fetching $url');
  }

  Future<void> checkUpdate({CoreChannel? channel}) async {
    final target = channel ?? state.channel;
    state = state.copyWith(
      channel: target,
      installedManifest: _readInstalledManifest(target),
      checking: true,
      clearError: true,
      clearRemote: true,
      clearAndroidRelease: true,
    );
    try {
      final raw = await _fetchText(target.manifestUrl);
      final manifest = CoreManifest.parse(raw);
      String? apkUrl;
      String? apkTag;
      if (PlatformUtils.isAndroid) {
        final match = await _findMatchingAndroidApk(target);
        apkUrl = match?.$1;
        apkTag = match?.$2;
      }
      state = state.copyWith(
        remoteManifest: manifest,
        checking: false,
        androidReleaseUrl: apkUrl,
        androidReleaseTag: apkTag,
      );
    } catch (e) {
      state = state.copyWith(checking: false, error: e.toString());
    }
  }

  Future<(String, String)?> _findMatchingAndroidApk(CoreChannel channel) async {
    try {
      final raw = await _fetchText(_appReleasesApi);
      final list = jsonDecode(raw) as List<dynamic>;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final isPre = item['prerelease'] as bool? ?? false;
        if (channel == CoreChannel.beta && !isPre) continue;
        if (channel == CoreChannel.stable && isPre) continue;
        final tag = item['tag_name'] as String? ?? '';
        final assets = item['assets'] as List<dynamic>? ?? const [];
        for (final asset in assets) {
          if (asset is! Map<String, dynamic>) continue;
          final name = (asset['name'] as String? ?? '').toLowerCase();
          if (name.endsWith('.apk')) {
            final url = asset['browser_download_url'] as String?;
            if (url != null && url.isNotEmpty) return (url, tag);
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Switches the active channel. On desktop, hot-swaps immediately if the channel is already
  /// downloaded under `<workingDir>/cores/<channel>/`; otherwise checks the remote manifest.
  Future<void> switchChannel(CoreChannel channel) async {
    await ref.read(Preferences.coreChannel.notifier).update(channel.name);
    await CoreChannelPaths.writeActiveChannel(_workingDir, channel.name);
    final installed = _readInstalledManifest(channel);
    state = state.copyWith(
      channel: channel,
      installedManifest: installed,
      clearInstalled: installed == null,
      clearRemote: true,
      clearError: true,
    );

    if (PlatformUtils.isDesktop && CoreChannelPaths.resolveEngineExecutable(_workingDir, channel: channel.name) != null) {
      await _hotRestartEngine();
    }
    await checkUpdate(channel: channel);
  }

  /// Downloads, verifies SHA-256, extracts, and atomically hot-swaps the desktop core binaries.
  Future<void> installUpdate(CoreManifest manifest) async {
    if (!PlatformUtils.isDesktop || state.downloading) return;
    final asset = manifest.assetForCurrentPlatform();
    if (asset == null || asset.url.isEmpty) {
      state = state.copyWith(error: 'No core archive available for this platform.');
      return;
    }

    final workDir = _workingDir;
    final tempArchive = File(p.join(ref.read(appDirectoriesProvider).requireValue.tempDir.path, asset.filename));
    final staging = CoreChannelPaths.stagingDir(workDir, manifest.channel.name);
    final target = CoreChannelPaths.channelDir(workDir, manifest.channel.name);
    final backup = CoreChannelPaths.backupDir(workDir, manifest.channel.name);

    state = state.copyWith(downloading: true, progress: 0, clearError: true);
    try {
      await tempArchive.parent.create(recursive: true);
      if (tempArchive.existsSync()) await tempArchive.delete();

      final ua = ref.read(httpClientProvider).userAgent;
      var downloaded = false;
      try {
        final result = await ref.read(hiddifyCoreServiceProvider).downloadFile(
          asset.url,
          tempArchive.path,
          userAgent: ua,
          onProgress: (received, total) {
            if (total > 0) {
              state = state.copyWith(progress: received / total);
            }
          },
        );
        downloaded = result.done && result.error == FetchUrlError.FETCH_URL_ERROR_NONE && tempArchive.existsSync();
      } catch (_) {
        // Fallback to direct Dio download.
      }
      if (!downloaded) {
        final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), receiveTimeout: const Duration(minutes: 5)));
        await dio.download(
          asset.url,
          tempArchive.path,
          options: Options(headers: {'User-Agent': ua}),
          onReceiveProgress: (received, total) {
            if (total > 0) {
              state = state.copyWith(progress: received / total);
            }
          },
        );
      }

      // Verify SHA-256 integrity before touching any installed core file.
      final bytes = await tempArchive.readAsBytes();
      final actualHash = sha256Hex(bytes);
      if (asset.sha256.isNotEmpty && actualHash != asset.sha256.toLowerCase()) {
        throw StateError('SHA-256 mismatch: expected ${asset.sha256}, got $actualHash');
      }

      // Extract .tar.gz into staging directory.
      if (staging.existsSync()) await staging.delete(recursive: true);
      await staging.create(recursive: true);
      final tarBytes = GZipDecoder().decodeBytes(bytes);
      final archive = TarDecoder().decodeBytes(tarBytes);
      for (final file in archive) {
        final outPath = p.normalize(p.join(staging.path, file.name));
        if (!p.isWithin(staging.path, outPath)) continue;
        if (file.isFile) {
          final outFile = File(outPath);
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(file.content as List<int>, flush: true);
          if (PlatformUtils.isLinux && p.basename(outPath) == 'HiddifyCli') {
            await Process.run('chmod', ['+x', outPath]);
          }
        } else {
          await Directory(outPath).create(recursive: true);
        }
      }
      await File(p.join(staging.path, 'core-manifest.json'))
          .writeAsString(const JsonEncoder.withIndent('  ').convert(manifest.toJson()), flush: true);

      // Disconnect and stop engine so Windows unlocks hiddify-core.dll / HiddifyCoreEngine.exe.
      final wasRunning = ref.read(serviceRunningProvider);
      if (wasRunning) {
        await ref.read(connectionRepositoryProvider).disconnect(byUser: false).run();
      }
      final coreIface = ref.read(hiddifyCoreServiceProvider).core;
      if (coreIface is CoreInterfaceDesktop) {
        await coreIface.stopEngine();
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));

      // Atomic directory swap.
      if (backup.existsSync()) await backup.delete(recursive: true);
      if (target.existsSync()) await target.rename(backup.path);
      await staging.rename(target.path);
      if (backup.existsSync()) {
        try {
          await backup.delete(recursive: true);
        } catch (_) {}
      }

      await ref.read(Preferences.coreChannel.notifier).update(manifest.channel.name);
      await CoreChannelPaths.writeActiveChannel(workDir, manifest.channel.name);
      ref.invalidate(coreVersionProvider);

      if (wasRunning) {
        await ref.read(connectionNotifierProvider.notifier).mayConnect();
      }

      state = state.copyWith(
        channel: manifest.channel,
        installedManifest: manifest,
        downloading: false,
        clearProgress: true,
      );
    } catch (e) {
      state = state.copyWith(downloading: false, clearProgress: true, error: e.toString());
    } finally {
      if (tempArchive.existsSync()) {
        try {
          await tempArchive.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> revertToBundled() async {
    if (!PlatformUtils.isDesktop || state.downloading) return;
    final workDir = _workingDir;
    final target = CoreChannelPaths.channelDir(workDir, state.channel.name);
    final wasRunning = ref.read(serviceRunningProvider);
    if (wasRunning) {
      await ref.read(connectionRepositoryProvider).disconnect(byUser: false).run();
    }
    final coreIface = ref.read(hiddifyCoreServiceProvider).core;
    if (coreIface is CoreInterfaceDesktop) {
      await coreIface.stopEngine();
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (target.existsSync()) {
      await target.delete(recursive: true);
    }
    ref.invalidate(coreVersionProvider);
    if (wasRunning) {
      await ref.read(connectionNotifierProvider.notifier).mayConnect();
    }
    state = state.copyWith(clearInstalled: true, clearError: true);
  }

  Future<void> _hotRestartEngine() async {
    final wasRunning = ref.read(serviceRunningProvider);
    if (wasRunning) {
      await ref.read(connectionRepositoryProvider).disconnect(byUser: false).run();
    }
    final coreIface = ref.read(hiddifyCoreServiceProvider).core;
    if (coreIface is CoreInterfaceDesktop) {
      await coreIface.stopEngine();
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    ref.invalidate(coreVersionProvider);
    if (wasRunning) {
      await ref.read(connectionNotifierProvider.notifier).mayConnect();
    }
  }
}
