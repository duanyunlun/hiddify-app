import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';

/// Authoritative remote rule-set repositories supported by the Rule Market.
enum RuleMarketSource {
  metaCubeX(
    id: 'metacubex',
    label: 'MetaCubeX',
    repoName: 'MetaCubeX/meta-rules-dat',
    branch: 'sing',
  ),
  sagerNet(
    id: 'sagernet',
    label: 'SagerNet Official',
    repoName: 'SagerNet/sing-geosite & sing-geoip',
    branch: 'rule-set',
  );

  const RuleMarketSource({
    required this.id,
    required this.label,
    required this.repoName,
    required this.branch,
  });

  final String id;
  final String label;
  final String repoName;
  final String branch;

  static const _metaBase = 'https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/sing/geo';
  static const _sagerGeositeBase = 'https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set';
  static const _sagerGeoipBase = 'https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set';

  String buildUrl({required String kind, required String name}) {
    final normalizedKind = kind == 'geoip' ? 'geoip' : 'geosite';
    return switch (this) {
      RuleMarketSource.metaCubeX => '$_metaBase/$normalizedKind/$name.srs',
      RuleMarketSource.sagerNet =>
        normalizedKind == 'geoip'
            ? '$_sagerGeoipBase/geoip-$name.srs'
            : '$_sagerGeositeBase/geosite-$name.srs',
    };
  }

  List<String> get treeApiUrls => switch (this) {
    RuleMarketSource.metaCubeX => const [
      'https://api.github.com/repos/MetaCubeX/meta-rules-dat/git/trees/sing?recursive=1',
    ],
    RuleMarketSource.sagerNet => const [
      'https://api.github.com/repos/SagerNet/sing-geosite/git/trees/rule-set?recursive=1',
      'https://api.github.com/repos/SagerNet/sing-geoip/git/trees/rule-set?recursive=1',
    ],
  };

  /// Parses GitHub Git Trees JSON entries into [RuleMarketItem]s.
  List<RuleMarketItem> parseTreePaths(Iterable<String> paths) {
    final items = <RuleMarketItem>[];
    final seen = <String>{};
    for (final rawPath in paths) {
      if (!rawPath.endsWith('.srs')) continue;
      String? kind;
      String? name;
      switch (this) {
        case RuleMarketSource.metaCubeX:
          if (rawPath.startsWith('geo/geosite/')) {
            kind = 'geosite';
            name = rawPath.substring('geo/geosite/'.length, rawPath.length - 4);
          } else if (rawPath.startsWith('geo/geoip/')) {
            kind = 'geoip';
            name = rawPath.substring('geo/geoip/'.length, rawPath.length - 4);
          }
        case RuleMarketSource.sagerNet:
          final fileName = rawPath.contains('/') ? rawPath.split('/').last : rawPath;
          if (fileName.startsWith('geosite-')) {
            kind = 'geosite';
            name = fileName.substring('geosite-'.length, fileName.length - 4);
          } else if (fileName.startsWith('geoip-')) {
            kind = 'geoip';
            name = fileName.substring('geoip-'.length, fileName.length - 4);
          }
      }
      if (kind == null || name == null || name.isEmpty || name.contains('/')) continue;
      final key = '$kind:$name';
      if (!seen.add(key)) continue;
      items.add(
        RuleMarketItem(
          id: key,
          name: name,
          title: name,
          category: kind == 'geoip' ? RuleMarketCategory.geoip : RuleMarketCategory.geosite,
          suggestedOutbound: kind == 'geoip' && name == 'cn' ? Outbound.direct : Outbound.proxy,
          kinds: [(kind: kind, name: name)],
          descriptionEn: kind == 'geoip' ? 'GeoIP rule set: $name' : 'GeoSite rule set: $name',
          descriptionZh: kind == 'geoip' ? 'GeoIP 地址集：$name' : 'GeoSite 域名集：$name',
        ),
      );
    }
    items.sort((a, b) => a.name.compareTo(b.name));
    return items;
  }
}

enum RuleMarketCategory {
  ai,
  streaming,
  globalDev,
  directCnSystem,
  adsPrivacy,
  geosite,
  geoip,
}

class RuleMarketItem {
  const RuleMarketItem({
    required this.id,
    required this.name,
    required this.title,
    required this.category,
    required this.suggestedOutbound,
    required this.kinds,
    required this.descriptionEn,
    required this.descriptionZh,
  });

  final String id;
  final String name;
  final String title;
  final RuleMarketCategory category;
  final Outbound suggestedOutbound;
  final List<({String kind, String name})> kinds;
  final String descriptionEn;
  final String descriptionZh;

  List<String> resolveUrls(RuleMarketSource source) => [
    for (final entry in kinds) source.buildUrl(kind: entry.kind, name: entry.name),
  ];

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return name.toLowerCase().contains(q) ||
        title.toLowerCase().contains(q) ||
        descriptionEn.toLowerCase().contains(q) ||
        descriptionZh.toLowerCase().contains(q);
  }
}

/// Curated offline rule-sets available immediately without hitting the GitHub API.
const List<RuleMarketItem> curatedRuleMarketItems = [
  // AI Services
  RuleMarketItem(
    id: 'curated:openai',
    name: 'openai',
    title: 'OpenAI / ChatGPT',
    category: RuleMarketCategory.ai,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'openai')],
    descriptionEn: 'ChatGPT, OpenAI API and CDN domains',
    descriptionZh: 'ChatGPT、OpenAI API 及相关域名',
  ),
  RuleMarketItem(
    id: 'curated:anthropic',
    name: 'anthropic',
    title: 'Anthropic / Claude',
    category: RuleMarketCategory.ai,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'anthropic')],
    descriptionEn: 'Claude web app and Anthropic API domains',
    descriptionZh: 'Claude 网页端及 Anthropic API 域名',
  ),
  RuleMarketItem(
    id: 'curated:google-gemini',
    name: 'google-gemini',
    title: 'Google Gemini',
    category: RuleMarketCategory.ai,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'google-gemini')],
    descriptionEn: 'Gemini and AI Studio domains',
    descriptionZh: 'Google Gemini 与 AI Studio 相关域名',
  ),
  RuleMarketItem(
    id: 'curated:category-ai-!cn',
    name: 'category-ai-!cn',
    title: 'AI Services (Non-CN)',
    category: RuleMarketCategory.ai,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'category-ai-!cn')],
    descriptionEn: 'Aggregated overseas AI platforms',
    descriptionZh: '海外主流 AI 服务汇总规则集',
  ),

  // Streaming
  RuleMarketItem(
    id: 'curated:youtube',
    name: 'youtube',
    title: 'YouTube',
    category: RuleMarketCategory.streaming,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'youtube')],
    descriptionEn: 'YouTube web, video streams and API',
    descriptionZh: 'YouTube 网页、视频流与 API 域名',
  ),
  RuleMarketItem(
    id: 'curated:netflix',
    name: 'netflix',
    title: 'Netflix',
    category: RuleMarketCategory.streaming,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'netflix'), (kind: 'geoip', name: 'netflix')],
    descriptionEn: 'Netflix domains and IP ranges',
    descriptionZh: 'Netflix 域名与 IP 地址段',
  ),
  RuleMarketItem(
    id: 'curated:disney',
    name: 'disney',
    title: 'Disney+',
    category: RuleMarketCategory.streaming,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'disney')],
    descriptionEn: 'Disney+ streaming domains',
    descriptionZh: 'Disney+ 流媒体相关域名',
  ),
  RuleMarketItem(
    id: 'curated:spotify',
    name: 'spotify',
    title: 'Spotify',
    category: RuleMarketCategory.streaming,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'spotify')],
    descriptionEn: 'Spotify music streaming and CDN',
    descriptionZh: 'Spotify 音乐流媒体与 CDN',
  ),
  RuleMarketItem(
    id: 'curated:tiktok',
    name: 'tiktok',
    title: 'TikTok',
    category: RuleMarketCategory.streaming,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'tiktok')],
    descriptionEn: 'TikTok international domains',
    descriptionZh: 'TikTok 国际版相关域名',
  ),

  // Global & Dev
  RuleMarketItem(
    id: 'curated:github',
    name: 'github',
    title: 'GitHub',
    category: RuleMarketCategory.globalDev,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'github')],
    descriptionEn: 'GitHub, GitHub Raw, Gist and Copilot',
    descriptionZh: 'GitHub 代码托管、Raw 与 Copilot 域名',
  ),
  RuleMarketItem(
    id: 'curated:google',
    name: 'google',
    title: 'Google',
    category: RuleMarketCategory.globalDev,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'google'), (kind: 'geoip', name: 'google')],
    descriptionEn: 'Google Search, Gmail, Drive and IP ranges',
    descriptionZh: 'Google 搜索、服务域名与 IP 段',
  ),
  RuleMarketItem(
    id: 'curated:telegram',
    name: 'telegram',
    title: 'Telegram',
    category: RuleMarketCategory.globalDev,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'telegram'), (kind: 'geoip', name: 'telegram')],
    descriptionEn: 'Telegram domains and data center IPs',
    descriptionZh: 'Telegram 域名及数据中心 IP 段',
  ),
  RuleMarketItem(
    id: 'curated:twitter',
    name: 'twitter',
    title: 'X / Twitter',
    category: RuleMarketCategory.globalDev,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'twitter')],
    descriptionEn: 'X (Twitter) web, API and media',
    descriptionZh: 'X (Twitter) 网页、API 与媒体域名',
  ),
  RuleMarketItem(
    id: 'curated:geolocation-!cn',
    name: 'geolocation-!cn',
    title: 'Non-CN Websites',
    category: RuleMarketCategory.globalDev,
    suggestedOutbound: Outbound.proxy,
    kinds: [(kind: 'geosite', name: 'geolocation-!cn')],
    descriptionEn: 'Global websites outside Mainland China',
    descriptionZh: '常见非中国大陆海外网站集合',
  ),

  // CN & System Direct
  RuleMarketItem(
    id: 'curated:cn',
    name: 'cn',
    title: 'China Mainland (GeoSite + GeoIP)',
    category: RuleMarketCategory.directCnSystem,
    suggestedOutbound: Outbound.direct,
    kinds: [(kind: 'geosite', name: 'cn'), (kind: 'geoip', name: 'cn')],
    descriptionEn: 'Mainland China domains and IP addresses',
    descriptionZh: '中国大陆常用域名与 IP 地址段',
  ),
  RuleMarketItem(
    id: 'curated:apple-cn',
    name: 'apple-cn',
    title: 'Apple CN Direct',
    category: RuleMarketCategory.directCnSystem,
    suggestedOutbound: Outbound.direct,
    kinds: [(kind: 'geosite', name: 'apple-cn')],
    descriptionEn: 'Apple CDN & App Store services accessible directly in CN',
    descriptionZh: 'Apple 国内直连 CDN 与下载服务',
  ),
  RuleMarketItem(
    id: 'curated:microsoft@cn',
    name: 'microsoft@cn',
    title: 'Microsoft CN Direct',
    category: RuleMarketCategory.directCnSystem,
    suggestedOutbound: Outbound.direct,
    kinds: [(kind: 'geosite', name: 'microsoft@cn')],
    descriptionEn: 'Microsoft / Windows Update direct CN domains',
    descriptionZh: '微软与 Windows 更新国内直连域名',
  ),
  RuleMarketItem(
    id: 'curated:steam@cn',
    name: 'steam@cn',
    title: 'Steam CN Download',
    category: RuleMarketCategory.directCnSystem,
    suggestedOutbound: Outbound.direct,
    kinds: [(kind: 'geosite', name: 'steam@cn')],
    descriptionEn: 'Steam game downloads served directly in CN',
    descriptionZh: 'Steam 游戏下载国内直连域名',
  ),
  RuleMarketItem(
    id: 'curated:private',
    name: 'private',
    title: 'Private / LAN',
    category: RuleMarketCategory.directCnSystem,
    suggestedOutbound: Outbound.direct,
    kinds: [(kind: 'geosite', name: 'private'), (kind: 'geoip', name: 'private')],
    descriptionEn: 'Local network domains and RFC1918 IPs',
    descriptionZh: '局域网域名与私有 IP 地址段',
  ),

  // Ads & Privacy
  RuleMarketItem(
    id: 'curated:category-ads-all',
    name: 'category-ads-all',
    title: 'Ads & Trackers',
    category: RuleMarketCategory.adsPrivacy,
    suggestedOutbound: Outbound.block,
    kinds: [(kind: 'geosite', name: 'category-ads-all')],
    descriptionEn: 'Comprehensive advertising and tracking domains',
    descriptionZh: '常见广告与隐私追踪域名拦截集',
  ),
  RuleMarketItem(
    id: 'curated:category-httpdns-cn',
    name: 'category-httpdns-cn',
    title: 'CN HTTPDNS Block',
    category: RuleMarketCategory.adsPrivacy,
    suggestedOutbound: Outbound.block,
    kinds: [(kind: 'geosite', name: 'category-httpdns-cn')],
    descriptionEn: 'Block HTTPDNS endpoints to prevent DNS leaks',
    descriptionZh: '拦截国内 HTTPDNS 减少分流绕过',
  ),
];
