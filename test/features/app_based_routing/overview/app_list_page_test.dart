import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/db/db.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/app_based_routing/data/app_proxy_data_source.dart';
import 'package:hiddify/features/app_based_routing/data/installed_apps_list.dart';
import 'package:hiddify/features/app_based_routing/data/selected_data_provider.dart';
import 'package:hiddify/features/app_based_routing/model/app_package_info.dart';
import 'package:hiddify/features/app_based_routing/model/per_app_proxy_mode.dart';
import 'package:hiddify/features/app_based_routing/overview/app_list_page.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const platformChannel = MethodChannel('com.hiddify.app/platform');

  late Db db;
  late AppProxyDao dao;
  late List<String> phonePackageNames;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = Db(NativeDatabase.memory());
    dao = AppProxyDao(db);
    phonePackageNames = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      platformChannel,
      (call) async {
        if (call.method == 'installed_package_names') {
          return phonePackageNames;
        }
        return null;
      },
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      platformChannel,
      null,
    );
    await db.close();
  });

  Future<ProviderContainer> makeContainer({
    required Future<List<AppPackageInfo>> Function() loader,
    required Future<bool> Function() openSettings,
  }) async {
    final container = ProviderContainer(
      overrides: [
        appProxyDataSourceProvider.overrideWithValue(dao),
        installedAppsLoaderProvider.overrideWithValue(loader),
        openAppSettingsProvider.overrideWithValue(openSettings),
      ],
    );
    await container.read(sharedPreferencesProvider.future);
    await container.read(translationsProvider.future);
    await container.read(Preferences.perAppProxyEnabled.notifier).update(true);
    await container.read(Preferences.perAppProxyMode.notifier).update(AppProxyMode.exclude);
    return container;
  }

  Future<void> pumpAppListPage(WidgetTester tester, ProviderContainer container) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AppListPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows empty-list permission guidance, opens settings, and reloads apps', (tester) async {
    var loaderCalls = 0;
    var settingsOpened = false;
    final container = await makeContainer(
      loader: () async {
        loaderCalls++;
        if (loaderCalls == 1) return [];
        phonePackageNames = ['com.example.user'];
        return const [
          AppPackageInfo(packageName: 'com.example.user', name: 'User App', icon: null),
        ];
      },
      openSettings: () async {
        settingsOpened = true;
        return true;
      },
    );
    addTearDown(container.dispose);

    final t = container.read(translationsProvider).requireValue.pages.settings.routing.appBasedRouting;
    await pumpAppListPage(tester, container);

    expect(find.text(t.emptyListTitle), findsOneWidget);
    expect(find.text(t.openAppSettings), findsOneWidget);
    expect(find.text(t.reloadList), findsOneWidget);

    await tester.tap(find.text(t.openAppSettings));
    await tester.pump();
    expect(settingsOpened, isTrue);

    await tester.tap(find.text(t.reloadList));
    await tester.pumpAndSettle();

    expect(loaderCalls, 2);
    expect(find.text('User App'), findsOneWidget);
    expect(find.text(t.emptyListTitle), findsNothing);
  });

  testWidgets('bulk selection shortcuts act on visible apps and respect hide system apps filter', (tester) async {
    const apps = [
      AppPackageInfo(packageName: 'com.example.a', name: 'Alpha', icon: null),
      AppPackageInfo(packageName: 'com.example.b', name: 'Beta', icon: null),
      AppPackageInfo(packageName: 'com.android.sys', name: 'System Service', icon: null, isSystemApp: true),
    ];
    phonePackageNames = [for (final a in apps) a.packageName];

    final container = await makeContainer(
      loader: () async => apps,
      openSettings: () async => false,
    );
    addTearDown(container.dispose);

    final t = container.read(translationsProvider).requireValue.pages.settings.routing.appBasedRouting;
    await pumpAppListPage(tester, container);

    Future<Set<String>> activeExclude() async {
      final result = await tester.runAsync(
        () => dao.watchActivePackages(phonePkgs: phonePackageNames.toSet(), mode: AppProxyMode.exclude).first,
      );
      return result!.toSet();
    }

    // Select all visible (user + system)
    await tester.tap(find.text(t.selectAll));
    await tester.pumpAndSettle();
    expect(await activeExclude(), {'com.example.a', 'com.example.b', 'com.android.sys'});

    // Deselect all visible
    await tester.tap(find.text(t.deselectAll));
    await tester.pumpAndSettle();
    expect(await activeExclude(), isEmpty);

    // Hide system apps, then Select all -> only user apps should be selected
    await tester.tap(find.text(t.hideSysApps));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.selectAll));
    await tester.pumpAndSettle();
    expect(await activeExclude(), {'com.example.a', 'com.example.b'});

    // Show system apps again, then Invert -> only system app should remain selected
    await tester.tap(find.text(t.hideSysApps));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.invertSelection));
    await tester.pumpAndSettle();
    expect(await activeExclude(), {'com.android.sys'});

    // Hide system apps (system app is selected but hidden), Invert visible -> user apps selected, system app kept
    await tester.tap(find.text(t.hideSysApps));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.invertSelection));
    await tester.pumpAndSettle();
    expect(await activeExclude(), {'com.example.a', 'com.example.b', 'com.android.sys'});
  });
}
