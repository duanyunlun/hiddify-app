import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/features/route_rules/model/quick_rule_parser.dart';
import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Simplified two-tab editor for `quick:direct` and `quick:proxy` rule lists.
class QuickRulesPage extends HookConsumerWidget {
  const QuickRulesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final qr = t.pages.settings.routing.quickRules;
    final notifier = ref.read(rulesNotifierProvider.notifier);

    final directController = useTextEditingController(
      text: formatQuickRuleLines(notifier.findQuickRule(Outbound.direct)),
    );
    final proxyController = useTextEditingController(
      text: formatQuickRuleLines(notifier.findQuickRule(Outbound.proxy)),
    );

    final directText = useListenableSelector(directController, () => directController.text);
    final proxyText = useListenableSelector(proxyController, () => proxyController.text);

    final directParsed = useMemoized(() => parseQuickRules(directText), [directText]);
    final proxyParsed = useMemoized(() => parseQuickRules(proxyText), [proxyText]);
    final hasAnyError = directParsed.hasErrors || proxyParsed.hasErrors;
    final saving = useState(false);

    Future<void> save() async {
      if (hasAnyError || saving.value) return;
      saving.value = true;
      try {
        await notifier.saveQuickRule(Outbound.direct, directParsed);
        await notifier.saveQuickRule(Outbound.proxy, proxyParsed);
        ref.read(inAppNotificationControllerProvider).showSuccessToast(qr.saved);
        if (context.mounted) context.pop();
      } finally {
        if (context.mounted) saving.value = false;
      }
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(qr.title),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton.icon(
                onPressed: hasAnyError || saving.value ? null : save,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(qr.save),
              ),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.arrow_outward_rounded, size: 18),
                text: '${qr.directTab} (${directParsed.totalCount})',
              ),
              Tab(
                icon: const Icon(Icons.vpn_lock_rounded, size: 18),
                text: '${qr.proxyTab} (${proxyParsed.totalCount})',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _QuickRuleEditorTab(
              controller: directController,
              parsed: directParsed,
              accentColor: Colors.green.shade700,
            ),
            _QuickRuleEditorTab(
              controller: proxyController,
              parsed: proxyParsed,
              accentColor: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickRuleEditorTab extends ConsumerWidget {
  const _QuickRuleEditorTab({
    required this.controller,
    required this.parsed,
    required this.accentColor,
  });

  final TextEditingController controller;
  final QuickRuleParseResult parsed;
  final Color accentColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final qr = t.pages.settings.routing.quickRules;
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (parsed.isEmpty && !parsed.hasErrors)
                  Chip(label: Text(qr.emptyCount)),
                if (parsed.domainSuffixes.isNotEmpty)
                  Chip(label: Text(qr.countSuffix(n: parsed.domainSuffixes.length))),
                if (parsed.domains.isNotEmpty)
                  Chip(label: Text(qr.countExact(n: parsed.domains.length))),
                if (parsed.domainKeywords.isNotEmpty)
                  Chip(label: Text(qr.countKeyword(n: parsed.domainKeywords.length))),
                if (parsed.domainRegexes.isNotEmpty)
                  Chip(label: Text(qr.countRegex(n: parsed.domainRegexes.length))),
                if (parsed.ipCidrs.isNotEmpty)
                  Chip(label: Text(qr.countIp(n: parsed.ipCidrs.length))),
              ],
            ),
            const Gap(12),
            TextField(
              controller: controller,
              maxLines: 14,
              minLines: 8,
              autocorrect: false,
              enableSuggestions: false,
              style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
              decoration: InputDecoration(
                hintText: qr.inputHint,
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: accentColor, width: 2),
                ),
              ),
            ),
            if (parsed.hasErrors) ...[
              const Gap(12),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.error_outline_rounded, size: 18, color: theme.colorScheme.onErrorContainer),
                          const Gap(8),
                          Expanded(
                            child: Text(
                              qr.fixErrors,
                              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onErrorContainer),
                            ),
                          ),
                        ],
                      ),
                      const Gap(6),
                      for (final err in parsed.errors)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            qr.lineError(line: err.lineNumber, reason: '${err.reason} (${err.rawLine})'),
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onErrorContainer),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const Gap(12),
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.help_outline_rounded),
                title: Text(qr.syntaxTitle),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    qr.syntaxGuide,
                    style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
