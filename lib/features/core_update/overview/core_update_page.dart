import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/features/about/widget/build_versions.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/core_update/model/core_manifest.dart';
import 'package:hiddify/features/core_update/notifier/core_update_notifier.dart';
import 'package:hiddify/utils/platform_utils.dart';
import 'package:hiddify/utils/uri_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Settings page showing both official upstream sing-box cores (Stable & Beta) side by side,
/// supporting one-click switching and independent per-channel updates.
class CoreUpdatePage extends ConsumerWidget {
  const CoreUpdatePage({super.key});

  String _channelLabel(TranslationsEn t, CoreChannel channel) {
    final cu = t.pages.settings.coreUpdate;
    return channel == CoreChannel.stable ? cu.stableChannel : cu.betaChannel;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final cu = t.pages.settings.coreUpdate;
    final state = ref.watch(coreUpdateNotifierProvider);
    final notifier = ref.read(coreUpdateNotifierProvider.notifier);
    final coreVersion = ref.watch(coreVersionProvider);
    final isRunning = ref.watch(serviceRunningProvider);
    final theme = Theme.of(context);

    final runningVersion = switch (coreVersion) {
      AsyncData(value: final v?) when v.version.isNotEmpty => v.version,
      _ => null,
    };

    final activeSlot = state.slot(state.activeChannel);
    final activeChannelName = _channelLabel(t, state.activeChannel);
    final activeSource = activeSlot.hasDownloadedOverride ? cu.downloaded : cu.bundled;
    final activeManifest = activeSlot.effectiveLocalManifest;

    final activeVersionText = isRunning && runningVersion != null
        ? '$runningVersion ($activeChannelName · $activeSource)'
        : activeManifest != null
        ? 'sing-box v${activeManifest.singboxVersion} ($activeChannelName · $activeSource)'
        : switch (coreVersion) {
            AsyncData(value: final v?) when v.version.isNotEmpty => '${v.version} ($activeChannelName · $activeSource)',
            AsyncLoading() => '…',
            _ => '$activeChannelName · $activeSource',
          };

    final activeAndroidSlot = state.slot(state.activeChannel);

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
                      if (PlatformUtils.isDesktop) ...[
                        const Gap(6),
                        Text(
                          cu.switchHint,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                      const Gap(12),
                      FilledButton.tonalIcon(
                        onPressed: state.isBusy || state.isCheckingAny ? null : () => notifier.checkAllUpdates(),
                        icon: state.isCheckingAny
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync_rounded, size: 18),
                        label: Text(cu.checkUpdate),
                      ),
                    ],
                  ),
                ),
              ),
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
              const Gap(12),
              for (final channel in CoreChannel.values) ...[
                _CoreChannelCard(
                  slot: state.slot(channel),
                  isActive: state.activeChannel == channel,
                  isBusy: state.isBusy,
                  isSwitching: state.switching,
                  runningVersion: runningVersion,
                  onSwitch: () async {
                    final ok = await notifier.activateChannel(channel);
                    if (ok && context.mounted) {
                      ref
                          .read(inAppNotificationControllerProvider)
                          .showSuccessToast(cu.switchedToast(channel: _channelLabel(t, channel)));
                    }
                  },
                  onInstall: (remote) async {
                    await notifier.installUpdate(remote);
                    if (context.mounted && ref.read(coreUpdateNotifierProvider).slot(channel).error == null) {
                      ref.read(inAppNotificationControllerProvider).showSuccessToast(cu.updatedToast);
                    }
                  },
                  onRevert: () async {
                    await notifier.revertToBundled(channel);
                    if (context.mounted) {
                      ref.read(inAppNotificationControllerProvider).showSuccessToast(cu.revertedToast);
                    }
                  },
                ),
                if (channel != CoreChannel.values.last) const Gap(12),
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
                        if (activeAndroidSlot.androidReleaseUrl != null) ...[
                          const Gap(12),
                          FilledButton.tonalIcon(
                            onPressed: () => UriUtils.tryLaunch(Uri.parse(activeAndroidSlot.androidReleaseUrl!)),
                            icon: const Icon(Icons.open_in_new_rounded, size: 18),
                            label: Text(cu.downloadApk(tag: activeAndroidSlot.androidReleaseTag ?? '')),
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

class _CoreChannelCard extends ConsumerWidget {
  const _CoreChannelCard({
    required this.slot,
    required this.isActive,
    required this.isBusy,
    required this.isSwitching,
    required this.runningVersion,
    required this.onSwitch,
    required this.onInstall,
    required this.onRevert,
  });

  final ChannelSlotState slot;
  final bool isActive;
  final bool isBusy;
  final bool isSwitching;
  final String? runningVersion;
  final VoidCallback onSwitch;
  final ValueChanged<CoreManifest> onInstall;
  final VoidCallback onRevert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final cu = t.pages.settings.coreUpdate;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final isStable = slot.channel == CoreChannel.stable;
    final channelTitle = isStable ? cu.stableChannel : cu.betaChannel;
    final local = slot.effectiveLocalManifest;
    final remote = slot.remoteManifest;
    final sourceLabel = slot.hasDownloadedOverride ? cu.downloaded : cu.bundled;

    final localVersionText = local != null
        ? 'sing-box v${local.singboxVersion} ($sourceLabel)'
        : slot.hasLocalBinary
        ? '${runningVersion ?? cu.bundled} ($sourceLabel)'
        : cu.notInstalled;

    final upToDate = isCoreUpToDate(
      remote: remote,
      installed: local,
      runningCoreVersion: isStable && slot.hasLocalBinary ? runningVersion : null,
    );

    final statusLabel = isActive
        ? cu.activeBadge
        : slot.hasLocalBinary
        ? cu.readyBadge
        : cu.notInstalled;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isActive ? BorderSide(color: scheme.primary, width: 1.5) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isStable ? Icons.verified_rounded : Icons.science_rounded,
                  color: isActive ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const Gap(8),
                Expanded(child: Text(channelTitle, style: theme.textTheme.titleMedium)),
                Chip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: isActive ? scheme.primaryContainer : null,
                  label: Text(
                    statusLabel,
                    style: isActive ? TextStyle(color: scheme.onPrimaryContainer) : null,
                  ),
                ),
              ],
            ),
            const Gap(8),
            Text(localVersionText, style: theme.textTheme.bodyMedium),
            if (remote != null) ...[
              const Gap(6),
              Text(
                '${cu.remoteVersion}: sing-box v${remote.singboxVersion}',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (remote.publishedAt.isNotEmpty)
                Text(
                  remote.publishedAt,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
            if (slot.downloading) ...[
              const Gap(12),
              Text(cu.downloading, style: theme.textTheme.labelMedium),
              const Gap(6),
              LinearProgressIndicator(value: slot.progress),
            ],
            if (slot.error != null) ...[
              const Gap(12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  slot.error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer),
                ),
              ),
            ],
            if (PlatformUtils.isDesktop) ...[
              const Gap(12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!isActive && slot.hasLocalBinary)
                    FilledButton.icon(
                      onPressed: isBusy ? null : onSwitch,
                      icon: isSwitching
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: Text(isSwitching ? cu.switching : cu.switchToCore),
                    ),
                  if (remote != null && !upToDate)
                    FilledButton.tonalIcon(
                      onPressed: isBusy ? null : () => onInstall(remote),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(slot.hasLocalBinary ? cu.installAndRestart : cu.downloadCore),
                    ),
                  if (remote != null && upToDate)
                    Chip(
                      avatar: const Icon(Icons.check_circle_outline_rounded, size: 16),
                      label: Text(cu.upToDate),
                    ),
                  if (slot.hasDownloadedOverride)
                    OutlinedButton.icon(
                      onPressed: isBusy ? null : onRevert,
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: Text(cu.revertBundled),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
