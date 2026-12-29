import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Release channel for the official upstream sing-box core.
enum CoreChannel {
  stable,
  beta;

  static CoreChannel fromName(String value) => value == 'beta' ? CoreChannel.beta : CoreChannel.stable;

  String get manifestUrl =>
      'https://github.com/duanyunlun/hiddify-core/releases/download/core-$name/core-manifest.json';
}

class CoreAssetInfo {
  const CoreAssetInfo({
    required this.filename,
    required this.url,
    required this.sha256,
    this.size = 0,
  });

  factory CoreAssetInfo.fromJson(Map<String, dynamic> json) => CoreAssetInfo(
    filename: json['filename'] as String? ?? '',
    url: json['url'] as String? ?? '',
    sha256: (json['sha256'] as String? ?? '').toLowerCase(),
    size: (json['size'] as num?)?.toInt() ?? 0,
  );

  final String filename;
  final String url;
  final String sha256;
  final int size;

  Map<String, dynamic> toJson() => {
    'filename': filename,
    'url': url,
    'sha256': sha256,
    'size': size,
  };
}

class CoreManifest {
  const CoreManifest({
    required this.channel,
    required this.coreVersion,
    required this.singboxVersion,
    required this.commit,
    required this.publishedAt,
    required this.assets,
  });

  factory CoreManifest.fromJson(Map<String, dynamic> json) {
    final rawAssets = json['assets'] as Map<String, dynamic>? ?? const {};
    return CoreManifest(
      channel: CoreChannel.fromName(json['channel'] as String? ?? 'stable'),
      coreVersion: json['core_version'] as String? ?? '',
      singboxVersion: json['singbox_version'] as String? ?? '',
      commit: json['commit'] as String? ?? '',
      publishedAt: json['published_at'] as String? ?? '',
      assets: {
        for (final entry in rawAssets.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: CoreAssetInfo.fromJson(entry.value as Map<String, dynamic>),
      },
    );
  }

  static CoreManifest parse(String rawJson) => CoreManifest.fromJson(jsonDecode(rawJson) as Map<String, dynamic>);

  final CoreChannel channel;
  final String coreVersion;
  final String singboxVersion;
  final String commit;
  final String publishedAt;
  final Map<String, CoreAssetInfo> assets;

  CoreAssetInfo? assetForCurrentPlatform({bool? isWindows, bool? isLinux, bool? isAndroid}) {
    final win = isWindows ?? Platform.isWindows;
    final linux = isLinux ?? Platform.isLinux;
    final android = isAndroid ?? Platform.isAndroid;
    if (win) return assets['windows-amd64'];
    if (linux) return assets['linux-amd64'];
    if (android) return assets['android'];
    return null;
  }

  Map<String, dynamic> toJson() => {
    'channel': channel.name,
    'core_version': coreVersion,
    'singbox_version': singboxVersion,
    'commit': commit,
    'published_at': publishedAt,
    'assets': {
      for (final entry in assets.entries) entry.key: entry.value.toJson(),
    },
  };
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString().toLowerCase();
