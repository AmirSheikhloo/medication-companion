import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medication_companion/core/storage/app_database.dart';
import 'package:medication_companion/features/profiles/data/profile_repository.dart';
import 'package:medication_companion/features/medications/presentation/settings_screens.dart';

void main() {
  test('profile rename validates input and preserves identity and selected profile', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = ProfileRepository(db);
    final a = await repo.createGuestProfile(forSelf: true, displayName: 'اول');
    final b = await repo.createGuestProfile(forSelf: false, displayName: 'دوم');
    await repo.renameProfile(a.id, ' نام جدید ');
    expect((await repo.profiles()).firstWhere((p) => p.id == a.id).displayName, 'نام جدید');
    expect((await repo.activeProfile())?.id, b.id);
    await expectLater(repo.renameProfile(a.id, ' '), throwsArgumentError);
  });

  testWidgets('failed reminder enable does not display a false active state', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ReminderSettingsScreen(
      initiallyEnabled: false, available: true,
      onEnable: () async => throw StateError('مجوز داده نشد'),
      onDisable: () async {}, onTest: () async {},
    )));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('مجوز اعلان‌ها: غیرفعال'), findsOneWidget);
    expect(find.textContaining('مجوز داده نشد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('help is a separate actionable guide', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HelpScreen()));
    await tester.tap(find.text('ثبت دارو و برنامه مصرف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('در داروها، افزودن دارو'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
