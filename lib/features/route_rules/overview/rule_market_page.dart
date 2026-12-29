import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hiddify/core/directories/directories_provider.dart';
import 'package:hiddify/core/http_client/http_client_provider.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/features/route_rules/model/rule_market_catalog.dart';
import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Rule Market browser supporting MetaCubeX (`meta-rules-dat` sing branch, default) and
/// SagerNet official (`sing-geosite` / `sing-geoip`) rule-sets.
class RuleMarketPage extends HookConsumerWidget {
  const RuleMarketPage({super.key});

  static const _cacheTtl = Duration(hours: 24);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final rm = t.pages.settings.routing.ruleMarket;
    final isZh = t.$meta.locale.languageCode.startsWith('zh');

    final source = useState(RuleMarketSource.metaCubeX);
    final query = useState('');
    final onlineItems = useState<List<RuleMarketItem>>(const []);
    final loadingOnline = useState(false);
    final onlineWarning = useState(false);
    final rules = ref.watch(rulesNotifierProvider);

    File cacheFile(RuleMarketSource s) {
      final workDir = ref.read(appDirectoriesProvider).requireValue.workingDir.path;
      return File('$workDir/rule_market_cache_${s.id}.json');
    }

    Future<List<String>> fetchTreePaths(RuleMarketSource s) async {
      final paths = <String>[];
      final ua = ref.read(httpClientProvider).userAgent;
      for (final apiUrl in s.treeApiUrls) {
        String? bodyText;
        try {
          final resp = await ref
              .read(hiddifyCoreServiceProvider)
              .fetchUrl(apiUrl, userAgent: ua, timeout: const Duration(seconds: 25));
          if (resp.statusCode == 200 && resp.body.isNotEmpty) {
            bodyText = utf8.decode(resp.body);
          }
        } catch (_) {
          // Fallback to direct Dio when core is unavailable.
        }
        if (bodyText == null) {
          final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 25)));
          final resp = await dio.get<String>(apiUrl, options: Options(headers: {'User-Agent': ua}));
          if (resp.statusCode == 200) {
            bodyText = resp.data;
          }
        }
        if (bodyText == null) {
          throw const HttpException('Empty GitHub tree response');
        }
        final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
        final tree = decoded['tree'] as List<dynamic>? ?? const [];
        for (final entry in tree) {
          if (entry is Map<String, dynamic>) {
            final p = entry['path'] as String?;
            if (p != null) paths.add(p);
          }
        }
      }
      return paths;
    }

    Future<void> loadOnline(RuleMarketSource s, {bool forceRefresh = false}) async {
      loadingOnline.value = true;
      onlineWarning.value = false;
      try {
        final file = cacheFile(s);
        if (!forceRefresh && file.existsSync()) {
          final stat = await file.stat();
          if (DateTime.now().difference(stat.modified) < _cacheTtl) {
            final cached = (jsonDecode(await file.readAsString()) as List<dynamic>).cast<String>();
            if (context.mounted && source.value == s) {
              onlineItems.value = s.parseTreePaths(cached);
              return;
            }
          }
        }
        final paths = await fetchTreePaths(s);
        final srsPaths = paths.where((p) => p.endsWith('.srs')).toList();
        await file.parent.create(recursive: true);
        await file.writeAsString(jsonEncode(srsPaths));
        if (context.mounted && source.value == s) {
          onlineItems.value = s.parseTreePaths(srsPaths);
        }
      } catch (_) {
        if (context.mounted && source.value == s) {
          onlineWarning.value = true;
          onlineItems.value = const [];
        }
      } finally {
        if (context.mounted && source.value == s) {
          loadingOnline.value = false;
        }
      }
    }

    useEffect(() {
      loadOnline(source.value);
      return null;
    }, [source.value]);

    bool isAdded(RuleMarketItem item) {
      final urls = item.resolveUrls(source.value).toSet();
      return rules.any((r) => urls.every(r.ruleSets.contains));
    }

    Future<void> addItem(RuleMarketItem item, Outbound outbound) async {
      final urls = item.resolveUrls(source.value);
      final added = await ref.read(rulesNotifierProvider.notifier).addMarketRule(
            name: item.title,
            outbound: outbound,
            ruleSets: urls,
          );
      final notifier = ref.read(inAppNotificationControllerProvider);
      if (added) {
        notifier.showSuccessToast(rm.addedToast(name: item.title));
      } else {
        notifier.showInfoToast(rm.alreadyExists(name: item.title));
      }
    }

    final q = query.value.trim();
    final filteredCurated = [
      for (final item in curatedRuleMarketItems)
        if (item.matches(q)) item,
    ];
    final curatedKeys = {
      for (final item in curatedRuleMarketItems)
        for (final k in item.kinds) '${k.kind}:${k.name}',
    };
    final filteredOnline = [
      for (final item in onlineItems.value)
        if (!curatedKeys.contains(item.id) && item.matches(q)) item,
    ].take(200).toList();

    String categoryLabel(RuleMarketCategory category) => switch (category) {
      RuleMarketCategory.ai => rm.catAi,
      RuleMarketCategory.streaming => rm.catStreaming,
      RuleMarketCategory.globalDev => rm.catGlobalDev,
      RuleMarketCategory.directCnSystem => rm.catDirectCnSystem,
      RuleMarketCategory.adsPrivacy => rm.catAdsPrivacy,
      _ => rm.onlineSection,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(rm.title),
        actions: [
          IconButton(
            tooltip: rm.refresh,
            onPressed: loadingOnline.value ? null : () => loadOnline(source.value, forceRefresh: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const Gap(8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedButton<RuleMarketSource>(
                        showSelectedIcon: false,
                        segments: [
                          for (final s in RuleMarketSource.values)
                            ButtonSegment(
                              value: s,
                              label: Text(s.label, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        selected: {source.value},
                        onSelectionChanged: (next) => source.value = next.first,
                      ),
                      const Gap(4),
                      Text(
                        '${source.value.repoName} (${source.value.branch})',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const Gap(12),
                      TextField(
                        autocorrect: false,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: rm.searchHint,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => query.value = v,
                      ),
                      const Gap(8),
                      if (loadingOnline.value)
                        Row(
                          children: [
                            const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                            const Gap(8),
                            Text(rm.loadingCatalog, style: Theme.of(context).textTheme.bodySmall),
                          ],
                        )
                      else if (onlineWarning.value)
                        Text(
                          rm.onlineFailed,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        )
                      else if (onlineItems.value.isNotEmpty)
                        Text(
                          rm.onlineLoaded(n: onlineItems.value.length),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
                ),
              ),
              if (filteredCurated.isEmpty && filteredOnline.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text(rm.noResults)),
                )
              else ...[
                if (filteredCurated.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    sliver: SliverToBoxAdapter(
                      child: Text(rm.curatedSection, style: Theme.of(context).textTheme.titleMedium),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: filteredCurated.length,
                    itemBuilder: (context, index) {
                      final item = filteredCurated[index];
                      return _MarketItemTile(
                        item: item,
                        source: source.value,
                        categoryLabel: categoryLabel(item.category),
                        description: isZh ? item.descriptionZh : item.descriptionEn,
                        added: isAdded(item),
                        onAdd: (outbound) => addItem(item, outbound),
                      );
                    },
                  ),
                ],
                if (filteredOnline.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    sliver: SliverToBoxAdapter(
                      child: Text(rm.onlineSection, style: Theme.of(context).textTheme.titleMedium),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: filteredOnline.length,
                    itemBuilder: (context, index) {
                      final item = filteredOnline[index];
                      return _MarketItemTile(
                        item: item,
                        source: source.value,
                        categoryLabel: item.category == RuleMarketCategory.geoip ? 'GeoIP' : 'GeoSite',
                        description: isZh ? item.descriptionZh : item.descriptionEn,
                        added: isAdded(item),
                        onAdd: (outbound) => addItem(item, outbound),
                      );
                    },
                  ),
                ],
              ],
              const SliverGap(24),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarketItemTile extends ConsumerWidget {
  const _MarketItemTile({
    required this.item,
    required this.source,
    required this.categoryLabel,
    required this.description,
    required this.added,
    required this.onAdd,
  });

  final RuleMarketItem item;
  final RuleMarketSource source;
  final String categoryLabel;
  final String description;
  final bool added;
  final ValueChanged<Outbound> onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rm = ref.watch(translationsProvider).requireValue.pages.settings.routing.ruleMarket;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.title, style: theme.textTheme.titleSmall),
                ),
                Chip(
                  label: Text(categoryLabel, style: theme.textTheme.labelSmall),
                  visualDensity: VisualDensity.compact,
                ),
                if (added) ...[
                  const Gap(6),
                  Chip(
                    avatar: const Icon(Icons.check_rounded, size: 14),
                    label: Text(rm.addedBadge, style: theme.textTheme.labelSmall),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
            const Gap(2),
            Text(
              description,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => onAdd(Outbound.proxy),
                  icon: const Icon(Icons.vpn_lock_rounded, size: 16),
                  label: Text(rm.addProxy),
                ),
                OutlinedButton.icon(
                  onPressed: () => onAdd(Outbound.direct),
                  icon: const Icon(Icons.arrow_outward_rounded, size: 16),
                  label: Text(rm.addDirect),
                ),
                OutlinedButton.icon(
                  onPressed: () => onAdd(Outbound.block),
                  icon: const Icon(Icons.block_rounded, size: 16),
                  label: Text(rm.addBlock),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
