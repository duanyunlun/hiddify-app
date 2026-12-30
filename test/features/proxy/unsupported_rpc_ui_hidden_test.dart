import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/core/theme/theme_extensions.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/connections/notifier/connections_notifier.dart';
import 'package:hiddify/features/connections/widget/connections_page.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_card.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/data/proxy_repository.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/model/proxy_failure.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_notifier.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_page.dart';
import 'package:hiddify/features/proxy/widget/proxy_tile.dart';
import 'package:hiddify/features/proxy/widget/upload_speed.dart';
import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/features/settings/overview/sections/auto_select_page.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NullActiveProfile extends ActiveProfile {
  @override
  Stream<ProfileEntity?> build() => Stream.value(null);
}

class _FixedPingStyle extends ProxyPingStyleNotifier {
  @override
  ProxyPingStyle build() => ProxyPingStyle.number;
}

class _FixedFlagMode extends ProxyFlagNotifier {
  @override
  ProxyFlag build() => ProxyFlag.both;
}

class _ConnectedNotifier extends ConnectionNotifier {
  @override
  Stream<ConnectionStatus> build() => Stream.value(const Connected());
}

class _FakeMainOutbounds extends MainOutboundsNotifier {
  _FakeMainOutbounds(this.list);
  final OutboundGroupList list;

  @override
  Stream<OutboundGroupList> build() => Stream.value(list);
}

class _FakeProxiesOverview extends ProxiesOverviewNotifier {
  _FakeProxiesOverview(this.group);
  final OutboundGroup group;

  @override
  Stream<OutboundGroup?> build() => Stream.value(group);

  @override
  List<OutboundGroup> get groups => [group];
}

class _FakeConnections extends ConnectionsNotifier {
  @override
  Stream<ConnectionList?> build() => Stream.value(ConnectionList());
}

class _NoRules extends RulesNotifier {
  @override
  List<Rule> build() => [];
}

class _FakeProxyRepository implements ProxyRepository {
  int uploadCalls = 0;

  @override
  TaskEither<ProxyFailure, Unit> uploadTest(String tag, int bytes, {int parallel = 1}) {
    uploadCalls++;
    return TaskEither.right(unit);
  }

  @override
  TaskEither<ProxyFailure, Unit> urlTest(String groupTag) => TaskEither.right(unit);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<ProviderContainer> createContainer({List<dynamic> overrides = const []}) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        translationsProvider.overrideWith((ref) => AppLocale.en.build()),
        activeProfileProvider.overrideWith(_NullActiveProfile.new),
        proxyPingStyleNotifierProvider.overrideWith(_FixedPingStyle.new),
        proxyFlagNotifierProvider.overrideWith(_FixedFlagMode.new),
        ...overrides.cast(),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sharedPreferencesProvider.future);
    await container.read(translationsProvider.future);
    return container;
  }

  testWidgets('ProxyTile keeps ping delay and hides UploadSpeedChip even with speed data', (tester) async {
    final repo = _FakeProxyRepository();
    final proxy = OutboundInfo(
      tag: 'node-1',
      tagDisplay: 'node-1',
      type: 'VLESS',
      urlTestDelay: 120,
      uploadSpeed: Int64(1024 * 1024),
      downloadSpeed: Int64(2 * 1024 * 1024),
    );
    final container = await createContainer(
      overrides: [
        proxyRepositoryProvider.overrideWithValue(repo),
        proxiesOverviewNotifierProvider.overrideWith(
          () => _FakeProxiesOverview(OutboundGroup(tag: 'select', items: [proxy])),
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: ProxyTile(proxy, selected: false, quiet: true, onTap: () {})),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('120'), findsOneWidget);
    expect(find.byType(UploadSpeedChip), findsNothing);
    expect(find.byIcon(Icons.speed_rounded), findsNothing);

    await tester.longPress(find.text('120'));
    await tester.pump();
    expect(repo.uploadCalls, 0);
  });

  testWidgets('ActiveProxyFooter hides UploadSpeedChip when connected', (tester) async {
    final server = OutboundInfo(
      tag: 'node-1',
      tagDisplay: 'node-1',
      type: 'AnyTLS',
      urlTestDelay: 175,
    );
    final list = OutboundGroupList(
      items: [OutboundGroup(tag: 'select', selected: 'node-1', items: [server])],
    );
    final container = await createContainer(
      overrides: [
        connectionNotifierProvider.overrideWith(_ConnectedNotifier.new),
        mainOutboundsNotifierProvider.overrideWith(() => _FakeMainOutbounds(list)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: const [ConnectionButtonTheme.light]),
          home: const Scaffold(body: ActiveProxyFooter()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('node-1'), findsOneWidget);
    expect(find.byType(UploadSpeedChip), findsNothing);
    expect(find.byIcon(Icons.speed_rounded), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('ProxiesOverviewPage hides unsupported sort options and clearUsedMarks', (tester) async {
    final proxy = OutboundInfo(tag: 'node-1', tagDisplay: 'node-1', type: 'VLESS', urlTestDelay: 120);
    final group = OutboundGroup(tag: 'select', selected: 'node-1', items: [proxy]);
    final container = await createContainer(
      overrides: [
        serviceRunningProvider.overrideWithValue(true),
        proxiesOverviewNotifierProvider.overrideWith(() => _FakeProxiesOverview(group)),
      ],
    );
    final t = await container.read(translationsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ProxiesOverviewPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.import_export_rounded));
    await tester.pumpAndSettle();
    expect(find.text(t.pages.proxies.sortOptions.upload), findsNothing);
    expect(find.text(t.pages.proxies.sortOptions.download), findsNothing);
    expect(find.text(t.pages.proxies.sortOptions.lastUse), findsNothing);
    expect(find.text(t.pages.proxies.sortOptions.delay), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(MaterialLocalizations.of(tester.element(find.byType(ProxiesOverviewPage))).showMenuTooltip));
    await tester.pumpAndSettle();
    expect(find.text(t.pages.proxies.clearUsedMarks), findsNothing);
    expect(find.text(t.pages.proxies.signalStyle), findsOneWidget);
  });

  testWidgets('ConnectionsPage hides route test button', (tester) async {
    final container = await createContainer(
      overrides: [
        connectionsNotifierProvider.overrideWith(_FakeConnections.new),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ConnectionsPage()),
      ),
    );
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.alt_route_rounded), findsNothing);
  });

  testWidgets('AutoSelectPage hides real speed test section', (tester) async {
    final container = await createContainer(
      overrides: [
        rulesNotifierProvider.overrideWith(_NoRules.new),
        mainOutboundsNotifierProvider.overrideWith(() => _FakeMainOutbounds(OutboundGroupList())),
      ],
    );
    final t = await container.read(translationsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AutoSelectPage()),
      ),
    );
    await tester.pump();

    expect(find.text(t.pages.settings.autoSelect.realSpeedTest), findsNothing);
  });
}
