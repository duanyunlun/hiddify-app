import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/route_rules/model/quick_rule_parser.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';

void main() {
  group('parseQuickRules', () {
    test('ignores empty lines and comments, strips inline comments', () {
      const input = '''
        # Leading comment
        // Slash comment

        example.com # inline comment
        
      ''';
      final result = parseQuickRules(input);
      expect(result.hasErrors, isFalse);
      expect(result.domainSuffixes, ['example.com']);
      expect(result.totalCount, 1);
    });

    test('parses bare domains, wildcards, leading dots, and pasted URLs', () {
      const input = '''
        example.com, *.google.com
        .github.com
        https://sub.openai.com:8443/v1/chat?foo=bar
        http://api.example.org/path
      ''';
      final result = parseQuickRules(input);
      expect(result.hasErrors, isFalse);
      expect(result.domainSuffixes, [
        'example.com',
        'google.com',
        'github.com',
        'sub.openai.com',
        'api.example.org',
      ]);
    });

    test('parses exact domains with full: and = prefixes', () {
      const input = '''
        full:www.example.com
        =https://Exact.Example.Org/test
      ''';
      final result = parseQuickRules(input);
      expect(result.hasErrors, isFalse);
      expect(result.domains, ['www.example.com', 'exact.example.org']);
    });

    test('parses keywords with keyword: and *kw* syntax', () {
      const input = '''
        keyword:Tracker
        *ads-cdn*
      ''';
      final result = parseQuickRules(input);
      expect(result.hasErrors, isFalse);
      expect(result.domainKeywords, ['tracker', 'ads-cdn']);
    });

    test('parses mid-wildcard domains as anchored regexes', () {
      final result = parseQuickRules('api.*.example.com');
      expect(result.hasErrors, isFalse);
      expect(result.domainRegexes, [r'^api\..*\.example\.com$']);
      final re = RegExp(result.domainRegexes.single);
      expect(re.hasMatch('api.v1.example.com'), isTrue);
      expect(re.hasMatch('api.example.com'), isFalse);
    });

    test('parses regex: and /.../ including commas inside quantifiers', () {
      const input = '''
        regex:^cdn[0-9]{1,3}\\.example\\.com\$
        /(foo|bar){2,4}\\.net/
      ''';
      final result = parseQuickRules(input);
      expect(result.hasErrors, isFalse);
      expect(result.domainRegexes, [
        r'^cdn[0-9]{1,3}\.example\.com$',
        r'(foo|bar){2,4}\.net',
      ]);
    });

    test('parses IPv4, IPv6, CIDR, and host:port IP addresses', () {
      const input = '''
        1.1.1.1
        10.0.0.0/8
        192.168.1.5:8080
        2001:db8::1
        2001:db8::/32
        [::1]:443
        https://8.8.8.8:443/dns-query
      ''';
      final result = parseQuickRules(input);
      expect(result.hasErrors, isFalse);
      expect(result.ipCidrs, [
        '1.1.1.1/32',
        '10.0.0.0/8',
        '192.168.1.5/32',
        '2001:db8::1/128',
        '2001:db8::/32',
        '::1/128',
        '8.8.8.8/32',
      ]);
    });

    test('deduplicates entries preserving order', () {
      const input = '''
        example.com
        *.example.com
        EXAMPLE.COM
        1.1.1.1
        1.1.1.1/32
      ''';
      final result = parseQuickRules(input);
      expect(result.domainSuffixes, ['example.com']);
      expect(result.ipCidrs, ['1.1.1.1/32']);
    });

    test('reports invalid regex and malformed entries with line numbers', () {
      const input = '''
        example.com
        regex:[unclosed
        not_a_domain
        999.999.999.999
        10.0.0.0/99
      ''';
      final result = parseQuickRules(input);
      expect(result.domainSuffixes, ['example.com']);
      expect(result.errors.map((e) => e.lineNumber).toList(), [2, 3, 4, 5]);
    });

    test('round-trips a Rule through formatQuickRuleLines and parseQuickRules', () {
      final original = Rule(
        name: quickDirectRuleName,
        outbound: Outbound.direct,
        domainSuffixes: ['baidu.com', 'qq.com'],
        domains: ['www.example.com'],
        domainKeywords: ['cn-cdn'],
        domainRegexes: [r'^edge-\d+\.example\.com$'],
        ipCidrs: ['10.0.0.0/8', '1.2.3.4/32'],
      );
      final text = formatQuickRuleLines(original);
      final parsed = parseQuickRules(text);
      expect(parsed.hasErrors, isFalse);
      expect(parsed.domainSuffixes, original.domainSuffixes);
      expect(parsed.domains, original.domains);
      expect(parsed.domainKeywords, original.domainKeywords);
      expect(parsed.domainRegexes, original.domainRegexes);
      expect(parsed.ipCidrs, original.ipCidrs);
    });
  });

  group('extractQuickEntryFromConnection', () {
    test('prefers host and strips port or trailing dot', () {
      expect(
        extractQuickEntryFromConnection(host: 'API.Example.COM:443.', destination: '1.2.3.4:443'),
        'api.example.com',
      );
    });

    test('falls back to IP from destination when host is empty', () {
      expect(extractQuickEntryFromConnection(host: '', destination: '1.2.3.4:443'), '1.2.3.4');
      expect(extractQuickEntryFromConnection(host: '', destination: '[2001:db8::1]:443'), '2001:db8::1');
    });
  });
}
