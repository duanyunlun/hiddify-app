import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/proxy/active/ip_widget.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_notifier.dart';
import 'package:hiddify/features/proxy/widget/proxy_icon.dart';
import 'package:hiddify/features/proxy/widget/proxy_tile.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('extractCountryCodeFromTag', () {
    test('extracts valid ISO country codes from flag emojis', () {
      expect(extractCountryCodeFromTag('🇭🇰 香港 01'), 'HK');
      expect(extractCountryCodeFromTag('🇺🇸 US-1'), 'US');
      expect(extractCountryCodeFromTag('🇯🇵 Tokyo'), 'JP');
      expect(extractCountryCodeFromTag('🇹🇼 TW'), 'TW');
      expect(extractCountryCodeFromTag('🇸🇬 SG | Fast'), 'SG');
      expect(extractCountryCodeFromTag('🇩🇪 DE'), 'DE');
      expect(extractCountryCodeFromTag('🇬🇧 UK'), 'GB');
    });

    test('returns null when no valid flag emoji is present', () {
      expect(extractCountryCodeFromTag('hy2-cloud'), isNull);
      expect(extractCountryCodeFromTag('anytls-cloud'), isNull);
      expect(extractCountryCodeFromTag(''), isNull);
      // Invalid regional indicator pair ("ZZ")
      expect(extractCountryCodeFromTag('🇿🇿 Unknown'), isNull);
      // Single regional indicator
      expect(extractCountryCodeFromTag('🇺 OnlyOne'), isNull);
    });
  });

  group('proxyProtocolBadge', () {
    test('maps common sing-box proxy display types', () {
      expect(proxyProtocolBadge('Hysteria2'), 'HY2');
      expect(proxyProtocolBadge('hysteria'), 'HY');
      expect(proxyProtocolBadge('AnyTLS'), 'ANY');
      expect(proxyProtocolBadge('TUIC'), 'TUIC');
      expect(proxyProtocolBadge('Shadowsocks'), 'SS');
      expect(proxyProtocolBadge('ShadowTLS'), 'STLS');
      expect(proxyProtocolBadge('VLESS'), 'VL');
      expect(proxyProtocolBadge('VMess'), 'VM');
      expect(proxyProtocolBadge('Trojan'), 'TR');
      expect(proxyProtocolBadge('WireGuard'), 'WG');
      expect(proxyProtocolBadge('Naive'), 'NV');
      expect(proxyProtocolBadge('SOCKS'), 'S5');
      expect(proxyProtocolBadge('HTTP'), 'HTTP');
      expect(proxyProtocolBadge('SSH'), 'SSH');
      expect(proxyProtocolBadge('Tor'), 'TOR');
      expect(proxyProtocolBadge('Tailscale'), 'TS');
      expect(proxyProtocolBadge('Direct'), 'DIR');
      expect(proxyProtocolBadge('CustomProto'), isNull);
      expect(proxyProtocolBadge(''), isNull);
    });
  });

  group('ProxyFallbackIcon', () {
    Future<void> pumpIcon(WidgetTester tester, OutboundInfo proxy) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: ProxyFallbackIcon(proxy))),
        ),
      );
    }

    testWidgets('renders bolt icon for URLTest groups', (tester) async {
      await pumpIcon(
        tester,
        OutboundInfo(tag: 'lowest', tagDisplay: 'lowest', type: 'URLTest', isGroup: true),
      );
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
    });

    testWidgets('renders protocol badge for known node types', (tester) async {
      await pumpIcon(
        tester,
        OutboundInfo(tag: 'hy2-cloud', tagDisplay: 'hy2-cloud', type: 'Hysteria2'),
      );
      expect(find.text('HY2'), findsOneWidget);
    });

    testWidgets('renders globe icon for unknown node types', (tester) async {
      await pumpIcon(
        tester,
        OutboundInfo(tag: 'mystery', tagDisplay: 'mystery', type: 'UnknownProtocol'),
      );
      expect(find.byIcon(Icons.public_rounded), findsOneWidget);
    });
  });

  group('ProxyTile icon fallback', () {
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      container = ProviderContainer(
        overrides: [
          activeProfileProvider.overrideWith(_NullActiveProfile.new),
          proxyPingStyleNotifierProvider.overrideWith(_FixedPingStyle.new),
          proxyFlagNotifierProvider.overrideWith(_FixedFlagMode.new),
        ],
      );
      await container.read(sharedPreferencesProvider.future);
      await container.read(translationsProvider.future);
    });

    tearDown(() => container.dispose());

    Future<void> pumpTile(WidgetTester tester, OutboundInfo proxy) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: ProxyTile(proxy, selected: false, quiet: true, onTap: () {}),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('renders IPCountryFlag when tag contains flag emoji without core IP', (tester) async {
      await pumpTile(
        tester,
        OutboundInfo(
          tag: '🇯🇵 Tokyo',
          tagDisplay: '🇯🇵 Tokyo',
          type: 'Hysteria2',
          urlTestDelay: 120,
        ),
      );
      final flagFinder = find.byType(IPCountryFlag);
      expect(flagFinder, findsOneWidget);
      expect(tester.widget<IPCountryFlag>(flagFinder).countryCode, 'JP');
      expect(find.byType(ProxyFallbackIcon), findsNothing);
    });

    testWidgets('renders ProxyFallbackIcon with badge when tag has no flag emoji or IP', (tester) async {
      await pumpTile(
        tester,
        OutboundInfo(
          tag: 'hy2-cloud',
          tagDisplay: 'hy2-cloud',
          type: 'Hysteria2',
          urlTestDelay: 131,
        ),
      );
      expect(find.byType(ProxyFallbackIcon), findsOneWidget);
      expect(find.text('HY2'), findsOneWidget);
      expect(find.byType(IPCountryFlag), findsNothing);
    });
  });
}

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
  ProxyFlag build() => ProxyFlag.bubble;
}
