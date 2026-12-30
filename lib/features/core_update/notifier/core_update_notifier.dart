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

class ChannelSlotState {
  const ChannelSlotState({
    required this.channel,
    this.downloadedManifest,
    this.bundledManifest,
    this.remoteManifest,
    this.hasLocalBinary = false,
    this.hasDownloadedOverride = false,
    this.checking = false,
    this.downloading = false,
    this.progress,
    this.error,
    this.androidReleaseUrl,
    this.androidReleaseTag,
  });

  final CoreChannel channel;
  final CoreManifest? downloadedManifest;
  final CoreManifest? bundledManifest;
  final CoreManifest? remoteManifest;
  final bool hasLocalBinary;
  final bool hasDownloadedOverride;
  final bool checking;
  final bool downloading;
  final double? progress;
  final String? error;
  final String? androidReleaseUrl;
  final String? androidReleaseTag;

  CoreManifest? get effectiveLocalManifest =>
      hasDownloadedOverride ? (downloadedManifest ?? bundledManifest) : bundledManifest;

  ChannelSlotState copyWith({
    CoreManifest? downloadedManifest,
    bool clearDownloadedManifest = false,
    CoreManifest? bundledManifest,
    bool clearBundledManifest = false,
    CoreManifest? remoteManifest,
    bool clearRemote = false,
    bool? hasLocalBinary,
    bool? hasDownloadedOverride,
    bool? checking,
    bool? downloading,
    double? progress,
    bool clearProgress = false,
    String? error,
    bool clearError = false,
    String? androidReleaseUrl,
    String? androidReleaseTag,
    bool clearAndroidRelease = false,
  }) => ChannelSlotState(
    channel: channel,
    downloadedManifest: clearDownloadedManifest ? null : (downloadedManifest ?? this.downloadedManifest),
    bundledManifest: clearBundledManifest ? null : (bundledManifest ?? this.bundledManifest),
    remoteManifest: clearRemote ? null : (remoteManifest ?? this.remoteManifest),
    hasLocalBinary: hasLocalBinary ?? this.hasLocalBinary,
    hasDownloadedOverride: hasDownloadedOverride ?? this.hasDownloadedOverride,
    checking: checking ?? this.checking,
    downloading: downloading ?? this.downloading,
    progress: clearProgress ? null : (progress ?? this.progress),
    error: clearError ? null : (error ?? this.error),
    androidReleaseUrl: clearAndroidRelease ? null : (androidReleaseUrl ?? this.androidReleaseUrl),
    androidReleaseTag: clearAndroidRelease ? null : (androidReleaseTag ?? this.androidReleaseTag),
  );
}

class CoreUpdateState {
  const CoreUpdateState({
    required this.activeChannel,
    required this.channels,
    this.switching = false,
    this.error,
  });

  final CoreChannel activeChannel;
  final Map<CoreChannel, ChannelSlotState> channels;
  final bool switching;
  final String? error;

  ChannelSlotState slot(CoreChannel ch) => channels[ch]!;

  bool get isBusy => switching || channels.values.any((s) => s.downloading);

  bool get isCheckingAny => channels.values.any((s) => s.checking);

  CoreUpdateState copyWith({
    CoreChannel? activeChannel,
    Map<CoreChannel, ChannelSlotState>? channels,
    bool? switching,
    String? error,
    bool clearError = false,
  }) => CoreUpdateState(
    activeChannel: activeChannel ?? this.activeChannel,
    channels: channels ?? this.channels,
    switching: switching ?? this.switching,
    error: clearError ? null : (error ?? this.error),
  );

  CoreUpdateState updateSlot(CoreChannel channel, ChannelSlotState next) => copyWith(
    channels: {...channels, channel: next},
  );
}

final coreUpdateNotifierProvider = NotifierProvider<CoreUpdateNotifier, CoreUpdateState>(CoreUpdateNotifier.new);

class CoreUpdateNotifier extends Notifier<CoreUpdateState> {
  static const _appReleasesApi = 'https://api.github.com/repos/duanyunlun/hiddify-app/releases';

  @override
  CoreUpdateState build() {
    final activeChannel = CoreChannel.fromName(ref.read(Preferences.coreChannel));
    return CoreUpdateState(
      activeChannel: activeChannel,
      channels: {
        CoreChannel.stable: _scanSlot(CoreChannel.stable),
        CoreChannel.beta: _scanSlot(CoreChannel.beta),
      },
    );
  }

  String get _workingDir => ref.read(appDirectoriesProvider).requireValue.workingDir.path;

  String get _appDir => CoreChannelPaths.defaultAppDir;

  CoreManifest? _readManifestFile(File file) {
    try {
      if (!file.existsSync()) return null;
      return CoreManifest.parse(file.readAsStringSync());
    } catch (_) {
      return null;
    }
  }

  ChannelSlotState _scanSlot(CoreChannel channel, {ChannelSlotState? previous}) {
    final downloadedManifest = _readManifestFile(CoreChannelPaths.manifestFile(_workingDir, channel.name));
    final bundledManifest = _readManifestFile(CoreChannelPaths.bundledManifestFile(_appDir, channel.name));
    final hasDownloadedOverride = CoreChannelPaths.hasDownloadedOverride(_workingDir, channel: channel.name);
    final hasLocalBinary = CoreChannelPaths.hasLocalCore(_workingDir, appDir: _appDir, channel: channel.name);
    return ChannelSlotState(
      channel: channel,
      downloadedManifest: downloadedManifest,
      bundledManifest: bundledManifest,
      remoteManifest: previous?.remoteManifest,
      hasLocalBinary: hasLocalBinary,
      hasDownloadedOverride: hasDownloadedOverride,
      checking: previous?.checking ?? false,
      downloading: previous?.downloading ?? false,
      progress: previous?.progress,
      error: previous?.error,
      androidReleaseUrl: previous?.androidReleaseUrl,
      androidReleaseTag: previous?.androidReleaseTag,
    );
  }

  void _refreshSlot(CoreChannel channel) {
    state = state.updateSlot(channel, _scanSlot(channel, previous: state.slot(channel)));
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

  Future<void> checkAllUpdates() async {
    state = state.copyWith(clearError: true);
    await Future.wait([
      checkUpdate(channel: CoreChannel.stable),
      checkUpdate(channel: CoreChannel.beta),
    ]);
  }

  Future<void> checkUpdate({required CoreChannel channel}) async {
    final scanned = _scanSlot(channel, previous: state.slot(channel));
    state = state.updateSlot(
      channel,
      scanned.copyWith(
        checking: true,
        clearError: true,
        clearRemote: true,
        clearAndroidRelease: true,
      ),
    );
    try {
      final raw = await _fetchText(channel.manifestUrl);
      final manifest = CoreManifest.parse(raw);
      String? apkUrl;
      String? apkTag;
      if (PlatformUtils.isAndroid) {
        final match = await _findMatchingAndroidApk(channel);
        apkUrl = match?.$1;
        apkTag = match?.$2;
      }
      state = state.updateSlot(
        channel,
        state.slot(channel).copyWith(
          remoteManifest: manifest,
          checking: false,
          androidReleaseUrl: apkUrl,
          androidReleaseTag: apkTag,
        ),
      );
    } catch (e) {
      state = state.updateSlot(
        channel,
        state.slot(channel).copyWith(checking: false, error: e.toString()),
      );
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

  /// Switches the active core channel. On desktop, hot-restarts the running engine unconditionally
  /// whenever switching between locally available cores (bundled or downloaded).
  Future<bool> activateChannel(CoreChannel channel) async {
    if (state.isBusy || channel == state.activeChannel) return false;
    if (PlatformUtils.isDesktop &&
        !CoreChannelPaths.hasLocalCore(_workingDir, appDir: _appDir, channel: channel.name)) {
      state = state.copyWith(error: 'Core binaries for ${channel.name} are not installed yet.');
      return false;
    }

    state = state.copyWith(switching: true, clearError: true);
    try {
      await ref.read(Preferences.coreChannel.notifier).update(channel.name);
      await CoreChannelPaths.writeActiveChannel(_workingDir, channel.name);
      state = state.copyWith(activeChannel: channel);

      if (PlatformUtils.isDesktop) {
        await _hotRestartEngine();
      } else {
        await checkUpdate(channel: channel);
      }

      _refreshSlot(CoreChannel.stable);
      _refreshSlot(CoreChannel.beta);
      state = state.copyWith(switching: false);
      return true;
    } catch (e) {
      state = state.copyWith(switching: false, error: e.toString());
      return false;
    }
  }

  /// Downloads, verifies SHA-256, extracts, and atomically installs a channel's desktop binaries.
  /// Only restarts the running engine if [manifest.channel] is the currently active channel.
  Future<void> installUpdate(CoreManifest manifest) async {
    final channel = manifest.channel;
    if (!PlatformUtils.isDesktop || state.isBusy) return;
    final asset = manifest.assetForCurrentPlatform();
    if (asset == null || asset.url.isEmpty) {
      state = state.updateSlot(
        channel,
        state.slot(channel).copyWith(error: 'No core archive available for this platform.'),
      );
      return;
    }

    final workDir = _workingDir;
    final tempArchive = File(p.join(ref.read(appDirectoriesProvider).requireValue.tempDir.path, asset.filename));
    final staging = CoreChannelPaths.stagingDir(workDir, channel.name);
    final target = CoreChannelPaths.channelDir(workDir, channel.name);
    final backup = CoreChannelPaths.backupDir(workDir, channel.name);
    final isActive = channel == state.activeChannel;

    state = state.updateSlot(
      channel,
      state.slot(channel).copyWith(downloading: true, progress: 0, clearError: true),
    );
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
              state = state.updateSlot(
                channel,
                state.slot(channel).copyWith(progress: received / total),
              );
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
              state = state.updateSlot(
                channel,
                state.slot(channel).copyWith(progress: received / total),
              );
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

      // Only stop the running engine if swapping the currently active channel.
      var wasRunning = false;
      if (isActive) {
        wasRunning = ref.read(serviceRunningProvider);
        if (wasRunning) {
          await ref.read(connectionRepositoryProvider).disconnect(byUser: false).run();
        }
        final coreIface = ref.read(hiddifyCoreServiceProvider).core;
        if (coreIface is CoreInterfaceDesktop) {
          await coreIface.stopEngine();
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }

      // Atomic directory swap.
      if (backup.existsSync()) await backup.delete(recursive: true);
      if (target.existsSync()) await target.rename(backup.path);
      await staging.rename(target.path);
      if (backup.existsSync()) {
        try {
          await backup.delete(recursive: true);
        } catch (_) {}
      }

      if (isActive) {
        await CoreChannelPaths.writeActiveChannel(workDir, channel.name);
        if (wasRunning) {
          await ref.read(connectionNotifierProvider.notifier).mayConnect();
        }
        ref.invalidate(coreVersionProvider);
      }

      state = state.updateSlot(
        channel,
        _scanSlot(channel, previous: state.slot(channel)).copyWith(
          downloading: false,
          clearProgress: true,
          clearError: true,
        ),
      );
    } catch (e) {
      state = state.updateSlot(
        channel,
        state.slot(channel).copyWith(downloading: false, clearProgress: true, error: e.toString()),
      );
    } finally {
      if (tempArchive.existsSync()) {
        try {
          await tempArchive.delete();
        } catch (_) {}
      }
    }
  }

  /// Removes a downloaded override for [channel], reverting it to its bundled binary.
  Future<void> revertToBundled(CoreChannel channel) async {
    if (!PlatformUtils.isDesktop || state.isBusy) return;
    final target = CoreChannelPaths.channelDir(_workingDir, channel.name);
    final isActive = channel == state.activeChannel;

    var wasRunning = false;
    if (isActive) {
      wasRunning = ref.read(serviceRunningProvider);
      if (wasRunning) {
        await ref.read(connectionRepositoryProvider).disconnect(byUser: false).run();
      }
      final coreIface = ref.read(hiddifyCoreServiceProvider).core;
      if (coreIface is CoreInterfaceDesktop) {
        await coreIface.stopEngine();
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }

    if (target.existsSync()) {
      await target.delete(recursive: true);
    }

    if (isActive) {
      if (wasRunning) {
        await ref.read(connectionNotifierProvider.notifier).mayConnect();
      }
      ref.invalidate(coreVersionProvider);
    }

    state = state.updateSlot(
      channel,
      _scanSlot(channel, previous: state.slot(channel)).copyWith(clearError: true),
    );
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
    if (wasRunning) {
      await ref.read(connectionNotifierProvider.notifier).mayConnect();
    }
    ref.invalidate(coreVersionProvider);
  }
}
