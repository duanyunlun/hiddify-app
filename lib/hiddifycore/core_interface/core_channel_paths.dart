import 'dart:io';

import 'package:hiddify/utils/platform_utils.dart';
import 'package:path/path.dart' as p;

/// Manages on-disk directories for downloaded dual-channel desktop core binaries under
/// `<workingDir>/cores/<channel>/`, avoiding writes to the bundled installation directory.
class CoreChannelPaths {
  const CoreChannelPaths._();

  static String coresRoot(String workingDir) => p.join(workingDir, 'cores');

  static File activeChannelFile(String workingDir) => File(p.join(coresRoot(workingDir), 'active_channel'));

  static Directory channelDir(String workingDir, String channel) => Directory(p.join(coresRoot(workingDir), channel));

  static Directory stagingDir(String workingDir, String channel) =>
      Directory(p.join(coresRoot(workingDir), '$channel.new'));

  static Directory backupDir(String workingDir, String channel) =>
      Directory(p.join(coresRoot(workingDir), '$channel.old'));

  static File manifestFile(String workingDir, String channel) =>
      File(p.join(channelDir(workingDir, channel).path, 'core-manifest.json'));

  static String get defaultAppDir => p.dirname(Platform.resolvedExecutable);

  static String bundledCoresRoot(String appDir) => p.join(appDir, 'cores');

  static Directory bundledChannelDir(String appDir, String channel) =>
      Directory(p.join(bundledCoresRoot(appDir), channel));

  static File bundledManifestFile(String appDir, String channel) =>
      File(p.join(bundledChannelDir(appDir, channel).path, 'core-manifest.json'));

  /// Reads the currently active channel (`"stable"` or `"beta"`), defaulting to `"stable"`.
  static String readActiveChannel(String workingDir) {
    try {
      final f = activeChannelFile(workingDir);
      if (f.existsSync()) {
        final value = f.readAsStringSync().trim();
        if (value == 'stable' || value == 'beta') return value;
      }
    } catch (_) {}
    return 'stable';
  }

  /// Writes the active channel marker used by [CoreProcess] and `CoreInterfaceDesktopTun`.
  static Future<void> writeActiveChannel(String workingDir, String channel) async {
    final normalized = channel == 'beta' ? 'beta' : 'stable';
    final f = activeChannelFile(workingDir);
    await f.parent.create(recursive: true);
    await f.writeAsString(normalized, flush: true);
  }

  /// Resolves a downloaded engine executable under `<workingDir>/cores/<channel>/`.
  static String? downloadedEngineExecutable(
    String workingDir, {
    required String channel,
    bool? isWindows,
    bool? isLinux,
  }) {
    final win = isWindows ?? PlatformUtils.isWindows;
    final linux = isLinux ?? PlatformUtils.isLinux;
    if (!win && !linux) return null;
    final dir = channelDir(workingDir, channel).path;
    final candidate = win ? p.join(dir, 'HiddifyCoreEngine.exe') : p.join(dir, 'HiddifyCli');
    return File(candidate).existsSync() ? candidate : null;
  }

  /// Resolves a downloaded console CLI executable under `<workingDir>/cores/<channel>/`.
  static String? downloadedCliExecutable(
    String workingDir, {
    required String channel,
    bool? isWindows,
    bool? isLinux,
  }) {
    final win = isWindows ?? PlatformUtils.isWindows;
    final linux = isLinux ?? PlatformUtils.isLinux;
    if (!win && !linux) return null;
    final dir = channelDir(workingDir, channel).path;
    final candidate = win ? p.join(dir, 'HiddifyCore.exe') : p.join(dir, 'HiddifyCli');
    return File(candidate).existsSync() ? candidate : null;
  }

  /// Resolves a bundled engine executable under `<appDir>/cores/<channel>/` (falling back to
  /// root `<appDir>/` for `stable` so stable binaries are not duplicated).
  static String? bundledEngineExecutable(
    String appDir, {
    required String channel,
    bool? isWindows,
    bool? isLinux,
  }) {
    final win = isWindows ?? PlatformUtils.isWindows;
    final linux = isLinux ?? PlatformUtils.isLinux;
    if (!win && !linux) return null;
    final exe = win ? 'HiddifyCoreEngine.exe' : 'HiddifyCli';
    final channelCandidate = p.join(bundledChannelDir(appDir, channel).path, exe);
    if (File(channelCandidate).existsSync()) return channelCandidate;
    if (channel == 'stable') {
      final rootCandidate = p.join(appDir, exe);
      if (File(rootCandidate).existsSync()) return rootCandidate;
    }
    return null;
  }

  /// Resolves a bundled console CLI executable under `<appDir>/cores/<channel>/` (falling back to
  /// root `<appDir>/` for `stable`).
  static String? bundledCliExecutable(
    String appDir, {
    required String channel,
    bool? isWindows,
    bool? isLinux,
  }) {
    final win = isWindows ?? PlatformUtils.isWindows;
    final linux = isLinux ?? PlatformUtils.isLinux;
    if (!win && !linux) return null;
    final chDir = bundledChannelDir(appDir, channel).path;
    if (win) {
      final channelCli = p.join(chDir, 'HiddifyCore.exe');
      if (File(channelCli).existsSync()) return channelCli;
      if (channel == 'stable') {
        final rootCli = p.join(appDir, 'HiddifyCore.exe');
        if (File(rootCli).existsSync()) return rootCli;
        final legacyCli = p.join(appDir, 'HiddifyCli.exe');
        if (File(legacyCli).existsSync()) return legacyCli;
      }
      return null;
    }
    final channelCli = p.join(chDir, 'HiddifyCli');
    if (File(channelCli).existsSync()) return channelCli;
    if (channel == 'stable') {
      final rootCli = p.join(appDir, 'HiddifyCli');
      if (File(rootCli).existsSync()) return rootCli;
    }
    return null;
  }

  /// Resolves the engine executable for the active (or specified) channel on Windows/Linux.
  /// Priority: downloaded override under `<workingDir>/cores/<channel>/`, then bundled channel
  /// under `<appDir>` (if supplied).
  static String? resolveEngineExecutable(
    String workingDir, {
    String? appDir,
    String? channel,
    bool? isWindows,
    bool? isLinux,
  }) {
    final ch = channel ?? readActiveChannel(workingDir);
    final downloaded = downloadedEngineExecutable(workingDir, channel: ch, isWindows: isWindows, isLinux: isLinux);
    if (downloaded != null) return downloaded;
    if (appDir != null) {
      return bundledEngineExecutable(appDir, channel: ch, isWindows: isWindows, isLinux: isLinux);
    }
    return null;
  }

  /// Resolves the console CLI executable for admin_bgservice on Windows/Linux.
  /// Priority: downloaded override under `<workingDir>/cores/<channel>/`, then bundled channel
  /// under `<appDir>` (if supplied).
  static String? resolveCliExecutable(
    String workingDir, {
    String? appDir,
    String? channel,
    bool? isWindows,
    bool? isLinux,
  }) {
    final ch = channel ?? readActiveChannel(workingDir);
    final downloaded = downloadedCliExecutable(workingDir, channel: ch, isWindows: isWindows, isLinux: isLinux);
    if (downloaded != null) return downloaded;
    if (appDir != null) {
      return bundledCliExecutable(appDir, channel: ch, isWindows: isWindows, isLinux: isLinux);
    }
    return null;
  }

  static bool hasDownloadedOverride(
    String workingDir, {
    required String channel,
    bool? isWindows,
    bool? isLinux,
  }) =>
      downloadedEngineExecutable(workingDir, channel: channel, isWindows: isWindows, isLinux: isLinux) != null;

  static bool hasLocalCore(
    String workingDir, {
    required String appDir,
    required String channel,
    bool? isWindows,
    bool? isLinux,
  }) =>
      resolveEngineExecutable(
        workingDir,
        appDir: appDir,
        channel: channel,
        isWindows: isWindows,
        isLinux: isLinux,
      ) !=
      null;
}
