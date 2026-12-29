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

  /// Resolves a downloaded engine executable for the active channel on Windows/Linux, or null
  /// when no override is installed (caller falls back to the bundled binary).
  static String? resolveEngineExecutable(String workingDir, {String? channel, bool? isWindows, bool? isLinux}) {
    final win = isWindows ?? PlatformUtils.isWindows;
    final linux = isLinux ?? PlatformUtils.isLinux;
    if (!win && !linux) return null;
    final ch = channel ?? readActiveChannel(workingDir);
    final dir = channelDir(workingDir, ch).path;
    final candidate = win ? p.join(dir, 'HiddifyCoreEngine.exe') : p.join(dir, 'HiddifyCli');
    return File(candidate).existsSync() ? candidate : null;
  }

  /// Resolves a downloaded console CLI executable for admin_bgservice on Windows/Linux, or null
  /// when no override is installed.
  static String? resolveCliExecutable(String workingDir, {String? channel, bool? isWindows, bool? isLinux}) {
    final win = isWindows ?? PlatformUtils.isWindows;
    final linux = isLinux ?? PlatformUtils.isLinux;
    if (!win && !linux) return null;
    final ch = channel ?? readActiveChannel(workingDir);
    final dir = channelDir(workingDir, ch).path;
    final candidate = win ? p.join(dir, 'HiddifyCore.exe') : p.join(dir, 'HiddifyCli');
    return File(candidate).existsSync() ? candidate : null;
  }
}
