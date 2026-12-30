import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/db/db.dart';
import 'package:hiddify/features/app_based_routing/data/app_proxy_data_source.dart';
import 'package:hiddify/features/app_based_routing/model/per_app_proxy_mode.dart';
import 'package:hiddify/features/app_based_routing/model/pkg_flag.dart';

void main() {
  late Db db;
  late AppProxyDao dao;

  setUp(() {
    db = Db(NativeDatabase.memory());
    dao = AppProxyDao(db);
  });
  tearDown(() => db.close());

  Future<Set<String>> active(Set<String> phonePkgs, AppProxyMode mode) async =>
      (await dao.watchActivePackages(phonePkgs: phonePkgs, mode: mode).first).toSet();

  test('a pattern line covers the installed packages under its prefix', () async {
    const installed = {'ru.a', 'ru.b.c', 'rux.z', 'com.y', 'com.x'};
    await dao.applyAutoSelection(autoList: {'ru.*', 'com.x'}, mode: AppProxyMode.exclude);
    await dao.matchAutoPatterns(phonePkgs: installed);

    expect(await active(installed, AppProxyMode.exclude), {'ru.a', 'ru.b.c', 'com.x'});
    expect(await active(installed, AppProxyMode.include), isEmpty);
  });

  test('an app installed later is covered once patterns are matched again', () async {
    await dao.applyAutoSelection(autoList: {'ru.*'}, mode: AppProxyMode.exclude);
    await dao.matchAutoPatterns(phonePkgs: {'ru.a'});

    const later = {'ru.a', 'ru.new'};
    await dao.matchAutoPatterns(phonePkgs: later);
    expect(await active(later, AppProxyMode.exclude), {'ru.a', 'ru.new'});
  });

  test('an app the user removed stays removed when the list is applied again', () async {
    const installed = {'ru.a', 'ru.b'};
    await dao.applyAutoSelection(autoList: {'ru.*'}, mode: AppProxyMode.exclude);
    await dao.matchAutoPatterns(phonePkgs: installed);
    await dao.updatePkg(pkg: 'ru.a', mode: AppProxyMode.exclude);
    expect(await active(installed, AppProxyMode.exclude), {'ru.b'});

    await dao.applyAutoSelection(autoList: {'ru.*'}, mode: AppProxyMode.exclude);
    await dao.matchAutoPatterns(phonePkgs: installed);
    expect(await active(installed, AppProxyMode.exclude), {'ru.b'});
  });

  test('clearing auto selection removes the pattern and what it covered', () async {
    const installed = {'ru.a'};
    await dao.applyAutoSelection(autoList: {'ru.*'}, mode: AppProxyMode.exclude);
    await dao.matchAutoPatterns(phonePkgs: installed);
    await dao.clearAutoSelected(mode: AppProxyMode.exclude);

    await dao.matchAutoPatterns(phonePkgs: {'ru.a', 'ru.new'});
    expect(await active({'ru.a', 'ru.new'}, AppProxyMode.exclude), isEmpty);
  });

  test('autoPatternMatches', () {
    expect(autoPatternMatches('ru.*', 'ru.rostel'), isTrue);
    expect(autoPatternMatches('ru.*', 'rux.a'), isFalse);
    expect(autoPatternMatches('ru.*', 'ru'), isFalse);
    expect(autoPatternMatches('com.x', 'com.x'), isFalse);
  });

  test('selectPkgs marks unselected and force-deselected apps while keeping other modes intact', () async {
    await dao.applyAutoSelection(autoList: {'com.auto', 'com.auto.off'}, mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.auto.off', mode: AppProxyMode.exclude); // forceDeselection
    await dao.updatePkg(pkg: 'com.other.mode', mode: AppProxyMode.include);

    await dao.selectPkgs(
      pkgs: {'com.new', 'com.auto', 'com.auto.off'},
      mode: AppProxyMode.exclude,
    );

    expect(
      await active({'com.new', 'com.auto', 'com.auto.off'}, AppProxyMode.exclude),
      {'com.new', 'com.auto', 'com.auto.off'},
    );
    expect(await active({'com.other.mode'}, AppProxyMode.include), {'com.other.mode'});

    final entries = {
      for (final e in await dao.watchAll(mode: AppProxyMode.exclude).first) e.pkgName: e.flags,
    };
    expect(PkgFlag.userSelection.check(entries['com.new']!), isTrue);
    expect(PkgFlag.userSelection.check(entries['com.auto']!), isTrue);
    expect(PkgFlag.autoSelection.check(entries['com.auto']!), isTrue);
    expect(PkgFlag.userSelection.check(entries['com.auto.off']!), isTrue);
    expect(PkgFlag.forceDeselection.check(entries['com.auto.off']!), isFalse);
    expect(PkgFlag.autoSelection.check(entries['com.auto.off']!), isTrue);
  });

  test('deselectPkgs removes user apps, force-deselects auto apps, and leaves out-of-scope apps', () async {
    await dao.applyAutoSelection(autoList: {'com.auto', 'com.auto.kept'}, mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.user', mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.outside', mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.other.mode', mode: AppProxyMode.include);

    await dao.deselectPkgs(
      pkgs: {'com.auto', 'com.user', 'com.unselected'},
      mode: AppProxyMode.exclude,
    );

    expect(
      await active({'com.auto', 'com.auto.kept', 'com.user', 'com.outside', 'com.unselected'}, AppProxyMode.exclude),
      {'com.auto.kept', 'com.outside'},
    );
    expect(await active({'com.other.mode'}, AppProxyMode.include), {'com.other.mode'});

    final entries = {
      for (final e in await dao.watchAll(mode: AppProxyMode.exclude).first) e.pkgName: e.flags,
    };
    expect(entries.containsKey('com.user'), isFalse);
    expect(entries.containsKey('com.unselected'), isFalse);
    expect(PkgFlag.autoSelection.check(entries['com.auto']!), isTrue);
    expect(PkgFlag.forceDeselection.check(entries['com.auto']!), isTrue);
  });

  test('invertPkgs flips each state within scope and preserves out-of-scope packages', () async {
    await dao.applyAutoSelection(autoList: {'com.auto', 'com.auto.off'}, mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.auto.off', mode: AppProxyMode.exclude); // forceDeselection
    await dao.updatePkg(pkg: 'com.user', mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.outside', mode: AppProxyMode.exclude);
    await dao.updatePkg(pkg: 'com.other.mode', mode: AppProxyMode.include);

    await dao.invertPkgs(
      pkgs: {'com.new', 'com.user', 'com.auto', 'com.auto.off'},
      mode: AppProxyMode.exclude,
    );

    expect(
      await active({'com.new', 'com.user', 'com.auto', 'com.auto.off', 'com.outside'}, AppProxyMode.exclude),
      {'com.new', 'com.auto.off', 'com.outside'},
    );
    expect(await active({'com.other.mode'}, AppProxyMode.include), {'com.other.mode'});

    final entries = {
      for (final e in await dao.watchAll(mode: AppProxyMode.exclude).first) e.pkgName: e.flags,
    };
    expect(entries.containsKey('com.user'), isFalse);
    expect(PkgFlag.userSelection.check(entries['com.new']!), isTrue);
    expect(PkgFlag.forceDeselection.check(entries['com.auto']!), isTrue);
    expect(PkgFlag.autoSelection.check(entries['com.auto']!), isTrue);
    expect(PkgFlag.userSelection.check(entries['com.auto.off']!), isTrue);
    expect(PkgFlag.forceDeselection.check(entries['com.auto.off']!), isFalse);
  });
}
