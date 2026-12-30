import 'package:flutter/services.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/features/app_based_routing/model/app_package_info.dart';
import 'package:hiddify/features/app_based_routing/model/per_app_proxy_mode.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _platformChannel = MethodChannel('com.hiddify.app/platform');

/// Requests the T/TAF 108-2022 runtime permission (`com.android.permission.GET_INSTALLED_APPS`)
/// enforced by Chinese Android ROMs on top of `QUERY_ALL_PACKAGES`. Returns `true` on stock
/// Android and non-Android platforms where the permission does not apply.
Future<bool> requestInstalledAppsPermission() async {
  if (!PlatformUtils.isAndroid) return true;
  try {
    return await _platformChannel.invokeMethod<bool>('request_installed_apps_permission') ?? true;
  } catch (_) {
    return true;
  }
}

/// Opens Android's app details/permissions settings screen for Hiddify.
Future<bool> openInstalledAppsSettings() async {
  if (!PlatformUtils.isAndroid) return false;
  try {
    return await _platformChannel.invokeMethod<bool>('open_app_settings') ?? false;
  } catch (_) {
    return false;
  }
}

/// The installed apps with their names and icons, to pick from; none but on Android. Heavy, see
/// installedPackageNames: only for a list on screen. Without Hiddify itself: Android always leaves it
/// out of its own VPN (VPNService.openTun), so picking it does nothing.
Future<List<AppPackageInfo>> installedApps({required bool hideSystem}) async {
  if (!PlatformUtils.isAndroid) return [];
  final own = (await PackageInfo.fromPlatform()).packageName;
  return (await InstalledApps.getInstalledApps(
    excludeSystemApps: hideSystem,
    excludeNonLaunchableApps: false,
    withIcon: true,
    detectPlatformType: false,
  ))
      .where((e) => e.packageName != own)
      .map(
        (e) => AppPackageInfo(
          packageName: e.packageName,
          name: e.name,
          icon: e.icon,
          isSystemApp: e.isSystemApp,
        ),
      )
      .toList();
}

final installedAppsLoaderProvider = Provider<Future<List<AppPackageInfo>> Function()>((ref) {
  return () async {
    await requestInstalledAppsPermission();
    return installedApps(hideSystem: false);
  };
});

final openAppSettingsProvider = Provider<Future<bool> Function()>((ref) => openInstalledAppsSettings);

/// Whether App-based routing keeps an app, by its package name, out of the VPN: the route rules never see it.
final appOutsideVpnProvider = Provider.autoDispose<bool Function(String)>((ref) {
  final mode = ref.watch(Preferences.perAppProxyModeInUse);
  final listed = switch (mode) {
    AppProxyMode.include => ref.watch(Preferences.includeApps).toSet(),
    AppProxyMode.exclude => ref.watch(Preferences.excludeApps).toSet(),
    null => const <String>{},
  };
  return (package) => switch (mode) {
    // with no app listed, Android lets every app into the VPN
    AppProxyMode.include => listed.isNotEmpty && !listed.contains(package),
    AppProxyMode.exclude => listed.contains(package),
    null => false,
  };
});
