import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:material_ui/material_ui.dart';
import 'package:world_flags/world_flags.dart';

const int _regionalIndicatorA = 0x1F1E6;
const int _regionalIndicatorZ = 0x1F1FF;

/// Extracts the first valid ISO 3166-1 alpha-2 country code represented by a
/// regional-indicator flag emoji pair in [text] (e.g. `🇯🇵 Tokyo` → `JP`).
String? extractCountryCodeFromTag(String text) {
  final runes = text.runes.toList(growable: false);
  for (var i = 0; i < runes.length - 1; i++) {
    final first = runes[i];
    final second = runes[i + 1];
    if (first >= _regionalIndicatorA &&
        first <= _regionalIndicatorZ &&
        second >= _regionalIndicatorA &&
        second <= _regionalIndicatorZ) {
      final code = String.fromCharCodes([
        65 + (first - _regionalIndicatorA),
        65 + (second - _regionalIndicatorA),
      ]);
      if (WorldCountry.maybeFromCodeShort(code) != null) {
        return code;
      }
    }
  }
  return null;
}

/// Maps common sing-box proxy display types to compact uppercase badges.
String? proxyProtocolBadge(String rawType) {
  final type = rawType.trim().toLowerCase();
  if (type.isEmpty) return null;
  if (type.contains('hysteria2') || type.contains('hy2')) return 'HY2';
  if (type.contains('hysteria')) return 'HY';
  if (type.contains('anytls')) return 'ANY';
  if (type.contains('tuic')) return 'TUIC';
  if (type.contains('shadowsocks')) return 'SS';
  if (type.contains('shadowtls')) return 'STLS';
  if (type.contains('vless')) return 'VL';
  if (type.contains('vmess')) return 'VM';
  if (type.contains('trojan')) return 'TR';
  if (type.contains('wireguard')) return 'WG';
  if (type.contains('naive')) return 'NV';
  if (type.contains('socks')) return 'S5';
  if (type.contains('http')) return 'HTTP';
  if (type.contains('ssh')) return 'SSH';
  if (type.contains('tor')) return 'TOR';
  if (type.contains('tailscale')) return 'TS';
  if (type.contains('direct')) return 'DIR';
  return null;
}

/// Clean icon/badge fallback for proxies and groups when no country flag is available.
class ProxyFallbackIcon extends StatelessWidget {
  const ProxyFallbackIcon(
    this.proxy, {
    super.key,
    this.size = 40.0,
    this.radius = 8.0,
    this.dim = false,
  });

  final OutboundInfo proxy;
  final double size;
  final double radius;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final inner = size - 8;

    final Color bg;
    final Color fg;
    if (dim) {
      bg = s.onSurface.withValues(alpha: .07);
      fg = s.onSurface.withValues(alpha: .42);
    } else if (proxy.isGroup) {
      bg = s.primaryContainer.withValues(alpha: .72);
      fg = s.onPrimaryContainer;
    } else {
      bg = s.secondaryContainer.withValues(alpha: .72);
      fg = s.onSecondaryContainer;
    }

    final Widget content;
    if (proxy.isGroup) {
      final isLowest =
          proxy.tagDisplay == lowestGroupTag ||
          proxy.typeWithoutStatus.toLowerCase().contains('urltest');
      final isBalance = proxy.tagDisplay == balanceGroupTag;
      final icon = isLowest
          ? Icons.bolt_rounded
          : isBalance
          ? Icons.call_split_rounded
          : Icons.layers_rounded;
      content = Icon(icon, size: inner * (isLowest ? 0.62 : 0.58), color: fg);
    } else if (proxyProtocolBadge(proxy.typeWithoutStatus) case final badge?) {
      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            badge,
            locale: const Locale('en'),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            style: TextStyle(
              fontSize: inner * 0.34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              height: 1,
              color: fg,
            ),
          ),
        ),
      );
    } else {
      content = Icon(Icons.public_rounded, size: inner * 0.58, color: fg);
    }

    return SizedBox.square(
      dimension: size,
      child: Center(
        child: Container(
          width: inner,
          height: inner,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: content,
        ),
      ),
    );
  }
}
