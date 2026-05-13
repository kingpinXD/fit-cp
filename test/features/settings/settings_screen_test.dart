import 'dart:io';

import 'package:drift/native.dart';
import 'package:fit_cp/data/database/app_database.dart';
import 'package:fit_cp/data/repositories/programme_repository.dart';
import 'package:fit_cp/data/sync/firebase_sync_manager.dart';
import 'package:fit_cp/features/programme/programme_notifier.dart';
import 'package:fit_cp/features/programme/programme_providers.dart';
import 'package:fit_cp/features/programme/widgets/programme_picker_dialog.dart';
import 'package:fit_cp/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _sampleA = '''
{
  "weeks": [
    {"week": 1, "days": [
      {"day": "Day A", "exercises": [
        {"name": "Squat", "sets": 3, "reps": "5", "rpe": "8", "order": 0}
      ]}
    ]}
  ]
}
''';

const String _sampleB = '''
{
  "weeks": [
    {"week": 1, "days": [
      {"day": "Push", "exercises": [
        {"name": "OHP", "sets": 3, "reps": "5", "rpe": "8", "order": 0}
      ]}
    ]}
  ]
}
''';

class _FakeFirebase extends FirebaseSyncManager {
  @override
  bool get isSignedIn => false;
  @override
  Future<bool> exportProgramme(String n, String i, String j) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  Future<List<dynamic>> setupOverrides() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    Future<String> assetLoader(String path) async {
      final filename = path.split('/').last;
      return File('test/resources/$filename').readAsString();
    }
    return [
      appDatabaseProvider.overrideWithValue(db),
      sharedPreferencesProvider.overrideWithValue(prefs),
      programmeRepositoryProvider.overrideWith(
        (ref) => ProgrammeRepository(
          db: ref.watch(appDatabaseProvider),
          prefs: ref.watch(sharedPreferencesProvider),
          assetLoader: assetLoader,
        ),
      ),
      firebaseSyncManagerProvider.overrideWithValue(_FakeFirebase()),
    ];
  }

  tearDown(() async => db.close());

  testWidgets('Switch Programme tile opens the picker dialog',
      (tester) async {
    final overrides = await setupOverrides();
    // Seed with two programmes so the picker has something to show.
    final container = ProviderContainer(overrides: overrides.cast());
    addTearDown(container.dispose);
    final notifier = container.read(programmeNotifierProvider.notifier);
    await notifier.importProgramme(_sampleA, 'first');
    await notifier.importProgramme(_sampleB, 'second');
    expect(container.read(programmeNameProvider), 'second');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: SettingsScreen(onBack: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the Switch Programme row.
    expect(find.text('Switch Programme'), findsOneWidget);
    await tester.tap(find.text('Switch Programme'));
    // Run real async (drift streams need a real event loop) then pump frames
    // so any dialog the async chain pushed lands in the widget tree.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    expect(
      find.byType(ProgrammePickerDialog),
      findsOneWidget,
      reason:
          'Tapping Switch Programme must open the picker. If this fails the '
          'await on availableProgrammesProvider.future is hanging because '
          'drift streams are lazy without an active listener.',
    );
    // Both programme names must be selectable.
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsOneWidget);
  });
}
