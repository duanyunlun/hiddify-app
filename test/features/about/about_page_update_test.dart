import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/app_info_entity.dart';
import 'package:hiddify/core/model/environment.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/about/widget/about_page.dart';
import 'package:hiddify/features/about/widget/build_versions.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// AboutPage keeps only local version/core info (and working directory on desktop),
/// with no upstream Hiddify release checker, problem reporter, or external links.
void main() {
  testWidgets('AboutPage hides upstream update checker, report, and external links', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        appInfoProvider.overrideWith(_Info.new),
        coreVersionProvider.overrideWith((ref) => null),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sharedPreferencesProvider.future);
    await container.read(appInfoProvider.future);
    final t = await container.read(translationsProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AboutPage()),
      ),
    );
    await tester.pump();

    expect(find.text('${t.common.version} 6.0.0'), findsOneWidget);
    expect(find.text(t.pages.about.checkForUpdate), findsNothing);
    expect(find.text(t.pages.about.betaUpdates), findsNothing);
    expect(find.text(t.pages.about.autoCheckUpdates), findsNothing);
    expect(find.text(t.pages.about.reportProblem), findsNothing);
    expect(find.text(t.pages.about.sourceCode), findsNothing);
    expect(find.text(t.pages.about.telegramChannel), findsNothing);
    expect(find.text(t.pages.about.termsAndConditions), findsNothing);
    expect(find.text(t.pages.about.privacyPolicy), findsNothing);
  });
}

class _Info extends AppInfo {
  @override
  Future<AppInfoEntity> build() async => const AppInfoEntity(
    name: 'Hiddify',
    version: '6.0.0',
    buildNumber: '60000',
    release: Release.general,
    operatingSystem: 'windows',
    operatingSystemVersion: '10',
    environment: Environment.prod,
  );
}
