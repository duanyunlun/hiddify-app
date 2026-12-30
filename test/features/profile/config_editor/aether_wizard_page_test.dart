import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/profile/config_editor/config_editor_data.dart';
import 'package:hiddify/features/profile/config_editor/model/config_schema.dart';
import 'package:hiddify/features/profile/config_editor/model/field_docs.dart';
import 'package:hiddify/features/profile/config_editor/pages/protocol_picker_page.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final data = ConfigEditorData(
    ConfigSchema.decode(File('assets/config_editor/config_schema.json').readAsStringSync()),
    FieldDocs.decode(File('assets/config_editor/config_field_docs.json').readAsStringSync()),
  );

  testWidgets('ProtocolPickerPage hides Aether while keeping standard sing-box protocols', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          translationsProvider.overrideWith((ref) => AppLocale.en.buildSync()),
        ],
        child: MaterialApp(home: ProtocolPickerPage(data: data)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aether'), findsNothing);

    await tester.enterText(find.byType(SearchBar), 'aether');
    await tester.pumpAndSettle();
    expect(find.text('Aether'), findsNothing);

    await tester.enterText(find.byType(SearchBar), 'vless');
    await tester.pumpAndSettle();
    expect(find.text('VLESS'), findsWidgets);
  });
}
