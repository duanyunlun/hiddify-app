import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/app_based_routing/data/auto_selection_repository.dart';
import 'package:hiddify/features/app_based_routing/model/per_app_proxy_mode.dart';
import 'package:hiddify/features/profile/add/add_profile_modal.dart';
import 'package:hiddify/features/profile/notifier/profile_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('FreeProfilesNotifier returns empty list without network calls', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final profiles = await container.read(freeProfilesNotifierProvider.future);
    expect(profiles, isEmpty);
  });

  test('AutoSelectionRepositoryImpl returns notFound locally without network calls', () async {
    final provider = Provider<AutoSelectionRepository>((ref) => AutoSelectionRepositoryImpl(ref: ref));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final (apps, result) = await container
        .read(provider)
        .getByAppProxyMode(mode: AppProxyMode.exclude, region: Region.cn);
    expect(apps, isNull);
    expect(result, AutoSelectionResult.notFound);
  });

  testWidgets('AddProfileOptions hides free switch and help button while keeping import actions', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(sharedPreferencesProvider.future);
    await container.read(translationsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: AddProfileOptions()),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('free')), findsNothing);
    expect(find.byKey(const ValueKey('help')), findsNothing);
    expect(find.byKey(const ValueKey('add_from_clipboard_button')), findsOneWidget);
    expect(find.byKey(const ValueKey('add_from_file_button')), findsOneWidget);
    expect(find.byKey(const ValueKey('add_manually_button')), findsOneWidget);
  });
}
