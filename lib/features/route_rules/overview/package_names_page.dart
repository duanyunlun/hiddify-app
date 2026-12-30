import 'package:dartx/dartx.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/app_based_routing/data/installed_apps_list.dart';
import 'package:hiddify/features/app_based_routing/model/app_package_info.dart';
import 'package:hiddify/features/route_rules/notifier/rule_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Picks the apps of a route rule. Apps that App-based routing keeps out of the VPN never reach the rules:
/// they can still be picked, but carry a mark, and a picked one says the rule won't apply to it.
class PackageNamesPage extends HookConsumerWidget {
  const PackageNamesPage({super.key, this.ruleListOrder});

  final int? ruleListOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final appBasedRouting = t.pages.settings.routing.appBasedRouting;
    final rule = ruleNotifierProvider(ruleListOrder);
    final selected = ref.watch(rule.select((value) => value.packageNames)).toList();

    final hideSystemApps = useState(false);
    final isSearching = useState(false);
    final searchQuery = useState('');
    final reloadTick = useState(0);
    final asyncApps = useFuture(useMemoized(() => ref.read(installedAppsLoaderProvider)(), [reloadTick.value]));

    useOnAppLifecycleStateChange((_, state) {
      if (state == AppLifecycleState.resumed &&
          asyncApps.connectionState == ConnectionState.done &&
          (asyncApps.data?.isEmpty ?? true)) {
        reloadTick.value++;
      }
    });

    final allApps = asyncApps.connectionState == ConnectionState.done ? asyncApps.data : null;
    final shownApps = useMemoized<List<AppPackageInfo>?>(
      () => allApps?.where((e) => !hideSystemApps.value || !e.isSystemApp).toList(),
      [allApps, hideSystemApps.value],
    );

    // The order is set when the list loads, so a tap doesn't move the row. Picked apps come first.
    final pickedAtStart = useMemoized(() => selected.toSet());
    final rows = useMemoized<List<(String, AppPackageInfo?)>?>(() {
      if (allApps == null || shownApps == null) return null;
      final installed = {for (final app in allApps) app.packageName};
      return [
        for (final pkg in pickedAtStart)
          if (!installed.contains(pkg)) (pkg, null),
        for (final app in shownApps)
          if (pickedAtStart.contains(app.packageName)) (app.packageName, app),
        for (final app in shownApps)
          if (!pickedAtStart.contains(app.packageName)) (app.packageName, app),
      ];
    }, [allApps, shownApps]);
    final query = searchQuery.value.toLowerCase();
    final shownRows = rows
        ?.filter(
          (row) =>
              query.isEmpty ||
              row.$1.toLowerCase().contains(query) ||
              (row.$2?.name.toLowerCase().contains(query) ?? false),
        )
        .toList();

    final outsideVpn = ref.watch(appOutsideVpnProvider);

    void save(List<String> packages) => ref.read(rule.notifier).update<List<dynamic>>(RuleEnum.packageName, packages);

    final visiblePkgs = [for (final row in shownRows ?? const <(String, AppPackageInfo?)>[]) row.$1];
    final visiblePkgSet = visiblePkgs.toSet();
    final selectedSet = selected.toSet();
    final hasSelectedVisible = visiblePkgs.any(selectedSet.contains);

    // the same chip row as the app list
    final chips = PreferredSize(
      preferredSize: const Size.fromHeight(48),
      child: SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          // centered rather than stretched to the row: a chip squeezed or stretched draws its label off center;
          // 6 dp above and below the label makes the 32 dp chip of M3, where Flutter's 8 dp gives about 37
          children: [
            Center(
              child: ChoiceChip(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                label: Text(appBasedRouting.hideSysApps),
                selected: hideSystemApps.value,
                onSelected: (value) => hideSystemApps.value = value,
              ),
            ),
            const Gap(8),
            Center(
              child: ActionChip(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                label: Text(appBasedRouting.selectAll),
                onPressed: visiblePkgs.isNotEmpty
                    ? () => save({...selected, ...visiblePkgs}.toList())
                    : null,
              ),
            ),
            const Gap(8),
            Center(
              child: ActionChip(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                label: Text(appBasedRouting.invertSelection),
                onPressed: visiblePkgs.isNotEmpty
                    ? () => save([
                        for (final pkg in selected)
                          if (!visiblePkgSet.contains(pkg)) pkg,
                        for (final pkg in visiblePkgs)
                          if (!selectedSet.contains(pkg)) pkg,
                      ])
                    : null,
              ),
            ),
            const Gap(8),
            Center(
              child: ActionChip(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                label: Text(appBasedRouting.deselectAll),
                onPressed: hasSelectedVisible
                    ? () => save([
                        for (final pkg in selected)
                          if (!visiblePkgSet.contains(pkg)) pkg,
                      ])
                    : null,
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: isSearching.value
          ? AppBar(
              title: TextFormField(
                onChanged: (value) => searchQuery.value = value.trim(),
                autofocus: true,
                decoration: InputDecoration(
                  hintText: "${localizations.searchFieldLabel}...",
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                ),
              ),
              leading: IconButton(
                onPressed: () {
                  searchQuery.value = '';
                  isSearching.value = false;
                },
                icon: const Icon(Icons.close),
                tooltip: localizations.cancelButtonLabel,
              ),
              bottom: chips,
            )
          : AppBar(
              title: Text(RuleEnum.packageName.present(t)),
              actions: [
                IconButton(
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => isSearching.value = true,
                  tooltip: localizations.searchFieldLabel,
                ),
                PopupMenuButton<void>(
                  icon: const Icon(Icons.more_vert_rounded),
                  itemBuilder: (_) => <PopupMenuEntry<void>>[
                    PopupMenuItem(
                      enabled: selected.isNotEmpty,
                      onTap: () => save([]),
                      child: Text(appBasedRouting.options.clearAllSelections),
                    ),
                  ],
                ),
              ],
              bottom: chips,
            ),
      body: shownRows == null
          ? const Center(child: CircularProgressIndicator())
          : shownRows.isEmpty
          ? (allApps ?? const []).isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.apps_outage_rounded, size: 48, color: theme.colorScheme.onSurfaceVariant),
                          const Gap(12),
                          Text(
                            appBasedRouting.emptyListTitle,
                            style: theme.textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          const Gap(8),
                          Text(
                            appBasedRouting.emptyListMsg,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            textAlign: TextAlign.center,
                          ),
                          const Gap(16),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => ref.read(openAppSettingsProvider)(),
                                icon: const Icon(Icons.settings_rounded),
                                label: Text(appBasedRouting.openAppSettings),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => reloadTick.value++,
                                icon: const Icon(Icons.refresh_rounded),
                                label: Text(appBasedRouting.reloadList),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: theme.colorScheme.onSurfaceVariant),
                          const Gap(12),
                          Text(
                            appBasedRouting.noMatchingApps,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
          : ListView.builder(
              itemCount: shownRows.length,
              itemBuilder: (context, index) {
                final (pkg, app) = shownRows[index];
                final isSelected = selected.contains(pkg);
                final outside = app != null && outsideVpn(pkg);
                final warn = outside && isSelected;
                final markColor = warn ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant;
                return CheckboxListTile.adaptive(
                  value: isSelected,
                  onChanged: (_) => save(isSelected ? [...selected.where((e) => e != pkg)] : [...selected, pkg]),
                  secondary: app?.icon == null
                      ? const SizedBox.square(dimension: 48, child: Icon(Icons.android_rounded))
                      : Image.memory(app!.icon!, width: 48, height: 48, cacheWidth: 48, cacheHeight: 48),
                  title: Row(
                    children: [
                      Flexible(child: Text(app?.name ?? pkg, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (outside) ...[
                        const Gap(4),
                        Tooltip(
                          message: appBasedRouting.outsideVpn,
                          child: Icon(Icons.remove_moderator_outlined, size: 16, color: markColor),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    warn
                        ? appBasedRouting.ruleWontApply
                        : app == null
                        ? appBasedRouting.notInstalled
                        : pkg,
                    style: theme.textTheme.bodySmall?.copyWith(color: warn ? markColor : null),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
    );
  }
}
