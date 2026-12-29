import 'dart:io';

import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';

/// Reserved names for the simplified quick-rule lists. They stay normal editable rules in
/// `route_rule.proto` and are created lazily when the user saves entries or quick-adds from
/// the Connections page.
const quickDirectRuleName = 'quick:direct';
const quickProxyRuleName = 'quick:proxy';

/// Returns the reserved rule name corresponding to [outbound] (`direct` or `proxy`).
String? quickRuleNameFor(Outbound outbound) => switch (outbound) {
  Outbound.direct => quickDirectRuleName,
  Outbound.proxy => quickProxyRuleName,
  _ => null,
};

/// Whether [rule] is one of the simplified quick-rule lists.
bool isQuickRule(Rule rule) => rule.name == quickDirectRuleName || rule.name == quickProxyRuleName;

class QuickRuleParseError {
  const QuickRuleParseError({
    required this.lineNumber,
    required this.rawLine,
    required this.reason,
  });

  final int lineNumber;
  final String rawLine;
  final String reason;

  @override
  String toString() => 'Line $lineNumber ($rawLine): $reason';
}

class QuickRuleParseResult {
  const QuickRuleParseResult({
    this.domains = const [],
    this.domainSuffixes = const [],
    this.domainKeywords = const [],
    this.domainRegexes = const [],
    this.ipCidrs = const [],
    this.errors = const [],
  });

  final List<String> domains;
  final List<String> domainSuffixes;
  final List<String> domainKeywords;
  final List<String> domainRegexes;
  final List<String> ipCidrs;
  final List<QuickRuleParseError> errors;

  bool get isEmpty =>
      domains.isEmpty &&
      domainSuffixes.isEmpty &&
      domainKeywords.isEmpty &&
      domainRegexes.isEmpty &&
      ipCidrs.isEmpty;

  bool get hasErrors => errors.isNotEmpty;

  int get totalCount =>
      domains.length +
      domainSuffixes.length +
      domainKeywords.length +
      domainRegexes.length +
      ipCidrs.length;

  /// Returns a [Rule] populated with these parsed matchers.
  Rule toRule({required Outbound outbound, int listOrder = 0, bool enabled = true}) {
    final name = quickRuleNameFor(outbound);
    if (name == null) {
      throw ArgumentError.value(outbound, 'outbound', 'Quick rules only support direct or proxy');
    }
    return Rule(
      listOrder: listOrder,
      enabled: enabled,
      name: name,
      outbound: outbound,
      domains: domains,
      domainSuffixes: domainSuffixes,
      domainKeywords: domainKeywords,
      domainRegexes: domainRegexes,
      ipCidrs: ipCidrs,
    );
  }
}

final _domainLabelPattern = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
final _wildcardDomainPattern = RegExp(r'^[a-z0-9*](?:[a-z0-9*-]*[a-z0-9*])?$');

/// Parses user-entered quick rules into structured sing-box matchers.
///
/// Supported syntax (one per line, or comma-separated on non-regex lines):
/// - Blank lines and `#` / `//` comments are ignored.
/// - `example.com`, `*.example.com`, `.example.com`, `https://sub.example.com/path` -> `domainSuffixes`
/// - `full:example.com` or `=example.com` -> `domains`
/// - `keyword:foo` or `*foo*` -> `domainKeywords`
/// - `api.*.example.com` (mid/multi-wildcard) -> compiled `domainRegexes`
/// - `regex:<pattern>` or `/<pattern>/` -> `domainRegexes` (validated via [RegExp])
/// - IPv4/IPv6/CIDR (`1.2.3.4`, `10.0.0.0/8`, `2001:db8::/32`, `[::1]:443`) -> `ipCidrs`
QuickRuleParseResult parseQuickRules(String input) {
  final domains = <String>[];
  final domainSuffixes = <String>[];
  final domainKeywords = <String>[];
  final domainRegexes = <String>[];
  final ipCidrs = <String>[];
  final errors = <QuickRuleParseError>[];

  final seenDomains = <String>{};
  final seenSuffixes = <String>{};
  final seenKeywords = <String>{};
  final seenRegexes = <String>{};
  final seenCidrs = <String>{};

  void addUnique(List<String> list, Set<String> seen, String value) {
    if (seen.add(value)) list.add(value);
  }

  final lines = input.split(RegExp(r'\r?\n'));
  for (var i = 0; i < lines.length; i++) {
    final lineNumber = i + 1;
    final trimmed = lines[i].trim();
    if (trimmed.isEmpty || trimmed.startsWith('#') || trimmed.startsWith('//')) {
      continue;
    }

    // Do not split on commas or strip `#` for regex lines because regexes can contain both.
    final lower = trimmed.toLowerCase();
    final isRegexLine =
        lower.startsWith('regex:') || (trimmed.startsWith('/') && trimmed.lastIndexOf('/') > 0);
    if (isRegexLine) {
      _parseToken(
        token: trimmed,
        lineNumber: lineNumber,
        rawLine: trimmed,
        addDomain: (v) => addUnique(domains, seenDomains, v),
        addSuffix: (v) => addUnique(domainSuffixes, seenSuffixes, v),
        addKeyword: (v) => addUnique(domainKeywords, seenKeywords, v),
        addRegex: (v) => addUnique(domainRegexes, seenRegexes, v),
        addCidr: (v) => addUnique(ipCidrs, seenCidrs, v),
        addError: errors.add,
      );
      continue;
    }

    final withoutComment = _stripInlineComment(trimmed);
    if (withoutComment.isEmpty) continue;
    for (final rawToken in withoutComment.split(',')) {
      final token = rawToken.trim();
      if (token.isEmpty) continue;
      _parseToken(
        token: token,
        lineNumber: lineNumber,
        rawLine: trimmed,
        addDomain: (v) => addUnique(domains, seenDomains, v),
        addSuffix: (v) => addUnique(domainSuffixes, seenSuffixes, v),
        addKeyword: (v) => addUnique(domainKeywords, seenKeywords, v),
        addRegex: (v) => addUnique(domainRegexes, seenRegexes, v),
        addCidr: (v) => addUnique(ipCidrs, seenCidrs, v),
        addError: errors.add,
      );
    }
  }

  return QuickRuleParseResult(
    domains: domains,
    domainSuffixes: domainSuffixes,
    domainKeywords: domainKeywords,
    domainRegexes: domainRegexes,
    ipCidrs: ipCidrs,
    errors: errors,
  );
}

String _stripInlineComment(String line) {
  final hashIdx = line.indexOf('#');
  if (hashIdx >= 0) {
    return line.substring(0, hashIdx).trim();
  }
  return line;
}

void _parseToken({
  required String token,
  required int lineNumber,
  required String rawLine,
  required void Function(String) addDomain,
  required void Function(String) addSuffix,
  required void Function(String) addKeyword,
  required void Function(String) addRegex,
  required void Function(String) addCidr,
  required void Function(QuickRuleParseError) addError,
}) {
  final lower = token.toLowerCase();

  // 1. regex:<pattern> or /<pattern>/
  if (lower.startsWith('regex:')) {
    final pattern = token.substring('regex:'.length).trim();
    if (pattern.isEmpty) {
      addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Empty regex pattern'));
      return;
    }
    try {
      RegExp(pattern);
      addRegex(pattern);
    } on FormatException catch (e) {
      addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Invalid regex: ${e.message}'));
    }
    return;
  }
  if (token.startsWith('/') && token.endsWith('/') && token.length > 2) {
    final pattern = token.substring(1, token.length - 1);
    try {
      RegExp(pattern);
      addRegex(pattern);
    } on FormatException catch (e) {
      addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Invalid regex: ${e.message}'));
    }
    return;
  }

  // 2. keyword:<kw>
  if (lower.startsWith('keyword:')) {
    final kw = token.substring('keyword:'.length).trim().toLowerCase();
    if (kw.isEmpty) {
      addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Empty keyword'));
      return;
    }
    addKeyword(kw);
    return;
  }

  // 3. full:<host> or =<host>
  if (lower.startsWith('full:') || token.startsWith('=')) {
    final raw = lower.startsWith('full:') ? token.substring('full:'.length) : token.substring(1);
    final host = _extractHost(raw.trim());
    if (host != null && _isValidDomain(host)) {
      addDomain(host);
    } else {
      addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Invalid exact domain'));
    }
    return;
  }

  // 4. *<kw>*
  if (token.startsWith('*') && token.endsWith('*') && token.length > 2) {
    final inner = token.substring(1, token.length - 1).trim().toLowerCase();
    if (inner.isNotEmpty && !inner.contains('*')) {
      addKeyword(inner);
      return;
    }
  }

  // 5. IPv4 / IPv6 / CIDR (including [ipv6]:port or ipv4:port)
  final cidr = _tryParseIpCidr(token);
  if (cidr != null) {
    addCidr(cidr);
    return;
  }

  // 6. URL extraction (if contains :// or /, try parsing host)
  var candidate = token;
  if (token.contains('://') || (token.contains('/') && !_looksLikeBareCidr(token))) {
    final extracted = _extractHost(token);
    if (extracted == null) {
      addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Invalid URL or host'));
      return;
    }
    final urlCidr = _tryParseIpCidr(extracted);
    if (urlCidr != null) {
      addCidr(urlCidr);
      return;
    }
    candidate = extracted;
  } else {
    candidate = _stripPort(candidate);
  }

  candidate = candidate.trim().toLowerCase();
  while (candidate.endsWith('.') && candidate.length > 1) {
    candidate = candidate.substring(0, candidate.length - 1);
  }
  if (candidate.isEmpty) {
    addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Empty rule entry'));
    return;
  }

  // 7. Wildcard host
  if (candidate.startsWith('*.') && !candidate.substring(2).contains('*')) {
    final suffix = candidate.substring(2);
    if (_isValidDomain(suffix)) {
      addSuffix(suffix);
      return;
    }
  } else if (candidate.startsWith('.') && !candidate.substring(1).contains('*')) {
    final suffix = candidate.substring(1);
    if (_isValidDomain(suffix)) {
      addSuffix(suffix);
      return;
    }
  } else if (candidate.contains('*')) {
    if (_isValidWildcardDomain(candidate)) {
      final escaped = candidate.split('*').map(RegExp.escape).join('.*');
      final pattern = '^$escaped\$';
      try {
        RegExp(pattern);
        addRegex(pattern);
        return;
      } on FormatException catch (e) {
        addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Invalid wildcard: ${e.message}'));
        return;
      }
    }
    addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Invalid wildcard domain'));
    return;
  }

  // 8. Bare domain -> domainSuffixes
  if (_isValidDomain(candidate)) {
    addSuffix(candidate);
    return;
  }

  addError(QuickRuleParseError(lineNumber: lineNumber, rawLine: rawLine, reason: 'Unrecognized domain or IP syntax'));
}

bool _looksLikeBareCidr(String token) {
  final parts = token.split('/');
  if (parts.length != 2) return false;
  return InternetAddress.tryParse(parts[0].trim()) != null;
}

String? _tryParseIpCidr(String token) {
  var cleaned = token.trim();
  if (cleaned.isEmpty) return null;

  // Handle CIDR notation
  if (cleaned.contains('/')) {
    final parts = cleaned.split('/');
    if (parts.length != 2) return null;
    final addr = InternetAddress.tryParse(parts[0].trim());
    final prefix = int.tryParse(parts[1].trim());
    if (addr == null || prefix == null) return null;
    final maxPrefix = addr.type == InternetAddressType.IPv4 ? 32 : 128;
    if (prefix < 0 || prefix > maxPrefix) return null;
    return '${addr.address}/$prefix';
  }

  // Handle [ipv6]:port or [ipv6]
  if (cleaned.startsWith('[')) {
    final endBracket = cleaned.indexOf(']');
    if (endBracket > 1) {
      cleaned = cleaned.substring(1, endBracket);
    }
  } else {
    // Handle ipv4:port (only when there is exactly one colon)
    final firstColon = cleaned.indexOf(':');
    if (firstColon > 0 && cleaned.lastIndexOf(':') == firstColon) {
      final hostPart = cleaned.substring(0, firstColon);
      if (InternetAddress.tryParse(hostPart)?.type == InternetAddressType.IPv4) {
        cleaned = hostPart;
      }
    }
  }

  final addr = InternetAddress.tryParse(cleaned);
  if (addr == null) return null;
  final prefix = addr.type == InternetAddressType.IPv4 ? 32 : 128;
  return '${addr.address}/$prefix';
}

String? _extractHost(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (!s.contains('://')) {
    s = 'https://$s';
  }
  final uri = Uri.tryParse(s);
  if (uri == null || uri.host.isEmpty) return null;
  return uri.host.toLowerCase();
}

String _stripPort(String host) {
  if (host.startsWith('[')) {
    final end = host.indexOf(']');
    if (end > 1) return host.substring(1, end);
    return host;
  }
  final firstColon = host.indexOf(':');
  if (firstColon > 0 && host.lastIndexOf(':') == firstColon) {
    final portPart = host.substring(firstColon + 1);
    if (int.tryParse(portPart) != null) {
      return host.substring(0, firstColon);
    }
  }
  return host;
}

bool _isValidDomain(String domain) {
  if (domain.length > 253 || !domain.contains('.')) return false;
  final labels = domain.split('.');
  if (labels.any((l) => l.isEmpty || !_domainLabelPattern.hasMatch(l))) return false;
  // Reject pure numeric strings like 999.999.999.999 which look like invalid IPv4 addresses.
  if (labels.every((l) => int.tryParse(l) != null)) return false;
  return true;
}

bool _isValidWildcardDomain(String domain) {
  if (!domain.contains('.')) return false;
  final labels = domain.split('.');
  return labels.every((l) => l.isNotEmpty && _wildcardDomainPattern.hasMatch(l));
}

/// Formats an existing [Rule] back into clean editable text lines for the Quick Rules editor.
String formatQuickRuleLines(Rule? rule) {
  if (rule == null) return '';
  final lines = <String>[
    ...rule.domainSuffixes,
    for (final d in rule.domains) 'full:$d',
    for (final kw in rule.domainKeywords) 'keyword:$kw',
    for (final rx in rule.domainRegexes) 'regex:$rx',
    ...rule.ipCidrs,
  ];
  return lines.join('\n');
}

/// Extracts a clean domain or IP entry suitable for quick-adding from a live connection.
String extractQuickEntryFromConnection({required String host, required String destination}) {
  var rawHost = host.trim().toLowerCase();
  while (rawHost.endsWith('.') && rawHost.length > 1) {
    rawHost = rawHost.substring(0, rawHost.length - 1);
  }
  final trimmedHost = _stripPort(rawHost);
  if (trimmedHost.isNotEmpty) {
    final asIp = _tryParseIpCidr(trimmedHost);
    if (asIp != null) return asIp.split('/').first;
    var normalized = trimmedHost;
    while (normalized.endsWith('.') && normalized.length > 1) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  final dest = destination.trim();
  if (dest.isEmpty) return '';
  final cidr = _tryParseIpCidr(dest);
  if (cidr != null) return cidr.split('/').first;
  return _stripPort(dest).toLowerCase();
}
