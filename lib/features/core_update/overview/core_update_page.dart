import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/features/about/widget/build_versions.dart';
import 'package:hiddify/features/core_update/model/core_manifest.dart';
import 'package:hiddify/features/core_update/notifier/core_update_notifier.dart';
import 'package:hiddify/utils/platform_utils.dart';
import 'package:hiddify/utils/uri_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Settings page for selecting Stable vs Beta official upstream sing-box core and updating it.
class CoreUpdatePage extends ConsumerWidget {
  const CoreUpdatePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final cu = t.pages.settings.coreUpdate;
    final state = ref.watch(coreUpdateNotifierProvider);
    final notifier = ref.read(coreUpdateNotifierProvider.notifier);
    final bundledVersion = ref.watch(coreVersionProvider);
    final theme = Theme.of(context);

    final activeVersionText = state.installedManifest != null
        ? 'sing-box v${state.installedManifest!.singboxVersion} (${state.installedManifest!.channel.name})'
        : switch (bundledVersion) {
            AsyncData(value: final v?) when v.version.isNotEmpty => '${v.version} (${cu.bundled})',
            AsyncLoading() => '…',
            _ => cu.bundled,
          };

    final remote = state.remoteManifest;
    final runningVersion = switch (bundledVersion) {
      AsyncData(value: final v?) => v.version,
      _ => null,
    };
    final isUpToDate = isCoreUpToDate(
      remote: remote,
      installed: state.installedManifest,
      runningCoreVersion: runningVersion,
    );

    return Scaffold(
      appBar: AppBar(title: Text(cu.title)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(cu.currentVersion, style: theme.textTheme.labelMedium),
                      const Gap(4),
                      Text(activeVersionText, style: theme.textTheme.titleMedium),
                      const Gap(12),
                      Text(cu.channelLabel, style: theme.textTheme.labelMedium),
                      const Gap(8),
                      SegmentedButton<CoreChannel>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: CoreChannel.stable, label: Text(cu.stableChannel)),
                          ButtonSegment(value: CoreChannel.beta, label: Text(cu.betaChannel)),
                        ],
                        selected: {state.channel},
                        onSelectionChanged: state.downloading
                            ? null
                            : (next) => notifier.switchChannel(next.first),
                      ),
                      const Gap(12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: state.checking || state.downloading ? null : () => notifier.checkUpdate(),
                            icon: state.checking
                                ? const SizedBox.square(
                                    dimension: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.sync_rounded, size: 18),
                            label: Text(cu.checkUpdate),
                          ),
                          if (PlatformUtils.isDesktop && state.installedManifest != null)
                            OutlinedButton.icon(
                              onPressed: state.downloading
                                  ? null
                                  : () async {
                                      await notifier.revertToBundled();
                                      ref.read(inAppNotificationControllerProvider).showSuccessToast(cu.revertedToast);
                                    },
                              icon: const Icon(Icons.restore_rounded, size: 18),
                              label: Text(cu.revertBundled),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (state.downloading) ...[
                const Gap(12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cu.downloading, style: theme.textTheme.titleSmall),
                        const Gap(8),
                        LinearProgressIndicator(value: state.progress),
                      ],
                    ),
                  ),
                ),
              ],
              if (state.error != null) ...[
                const Gap(12),
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      state.error!,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onErrorContainer),
                    ),
                  ),
                ),
              ],
              if (remote != null) ...[
                const Gap(12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cu.remoteVersion, style: theme.textTheme.labelMedium),
                        const Gap(4),
                        Text(
                          'sing-box v${remote.singboxVersion} (${remote.channel.name})',
                          style: theme.textTheme.titleMedium,
                        ),
                        if (remote.publishedAt.isNotEmpty) ...[
                          const Gap(4),
                          Text(
                            remote.publishedAt,
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                        const Gap(12),
                        if (PlatformUtils.isDesktop)
                          isUpToDate
                              ? Chip(
                                  avatar: const Icon(Icons.check_circle_outline_rounded, size: 16),
                                  label: Text(cu.upToDate),
                                )
                              : FilledButton.icon(
                                  onPressed: state.downloading
                                      ? null
                                      : () async {
                                          await notifier.installUpdate(remote);
                                          if (ref.read(coreUpdateNotifierProvider).error == null) {
                                            ref
                                                .read(inAppNotificationControllerProvider)
                                                .showSuccessToast(cu.updatedToast);
                                          }
                                        },
                                  icon: const Icon(Icons.download_rounded, size: 18),
                                  label: Text(cu.installAndRestart),
                                ),
                      ],
                    ),
                  ),
                ),
              ],
              if (PlatformUtils.isAndroid) ...[
                const Gap(12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.android_rounded),
                            const Gap(8),
                            Expanded(child: Text(cu.androidNoteTitle, style: theme.textTheme.titleSmall)),
                          ],
                        ),
                        const Gap(8),
                        Text(cu.androidNoteMsg, style: theme.textTheme.bodySmall),
                        if (state.androidReleaseUrl != null) ...[
                          const Gap(12),
                          FilledButton.tonalIcon(
                            onPressed: () => UriUtils.tryLaunch(Uri.parse(state.androidReleaseUrl!)),
                            icon: const Icon(Icons.open_in_new_rounded, size: 18),
                            label: Text(cu.downloadApk(tag: state.androidReleaseTag ?? '')),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
