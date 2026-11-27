import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prayer_times_app/core/theme/appearance_controller.dart';
import 'package:prayer_times_app/core/theme/appearance_preference.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store implements AppearanceStore {
  Object? value;
  bool failRead = false;
  bool failWrite = false;
  bool throwWrite = false;
  int reads = 0;
  final writes = <AppearancePreference>[];
  Completer<bool>? gate;

  @override
  Future<Object?> read() async {
    reads++;
    if (failRead) throw StateError('read');
    return value;
  }

  @override
  Future<bool> write(AppearancePreference preference) async {
    writes.add(preference);
    if (throwWrite) throw StateError('write');
    final pending = gate;
    gate = null;
    final success = pending != null ? await pending.future : !failWrite;
    if (success) value = preference.storageValue;
    return success;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('storage strings remain the version-one contract', () {
    expect(AppearancePreference.values.map((value) => value.storageValue),
        ['dark', 'light', 'system']);
    expect(AppearancePreference.decode('dark'), AppearancePreference.dark);
    expect(AppearancePreference.decode('light'), AppearancePreference.light);
    expect(AppearancePreference.decode('system'), AppearancePreference.system);
  });

  test('missing preference defaults to dark without writing', () async {
    final store = _Store();
    final controller = await AppearanceController.load(store);
    addTearDown(controller.dispose);
    expect(controller.preference, AppearancePreference.dark);
    expect(controller.lastConfirmedPreference, isNull);
    expect(controller.restored, isTrue);
    expect(controller.failure, isNull);
    expect(store.writes, isEmpty);
  });

  test(
      'malformed and unknown values safely fall back without repairing storage',
      () async {
    for (final raw in <Object>[
      '',
      'LIGHT',
      'unknown',
      3,
      true,
      <String>['dark']
    ]) {
      SharedPreferences.setMockInitialValues(
          {SharedPreferencesAppearanceStore.key: raw});
      final controller =
          await AppearanceController.load(SharedPreferencesAppearanceStore());
      expect(controller.preference, AppearancePreference.dark);
      expect(controller.lastConfirmedPreference, isNull);
      expect(controller.failure, isNull);
      expect(
          (await SharedPreferences.getInstance())
              .get(SharedPreferencesAppearanceStore.key),
          raw);
      controller.dispose();
    }
  });

  for (final choice in AppearancePreference.values) {
    test('${choice.storageValue} serializes and restores independently',
        () async {
      SharedPreferences.setMockInitialValues({});
      final controller =
          await AppearanceController.load(SharedPreferencesAppearanceStore());
      await controller.select(choice);
      expect(controller.lastConfirmedPreference, choice);
      expect(
          (await SharedPreferences.getInstance())
              .get(SharedPreferencesAppearanceStore.key),
          choice.storageValue);
      final restored =
          await AppearanceController.load(SharedPreferencesAppearanceStore());
      expect(restored.preference, choice);
      expect(restored.failure, isNull);
      controller.dispose();
      restored.dispose();
    });
  }

  test(
      'restoration completes before a provider is exposed and provider reads are inert',
      () async {
    final store = _Store()..value = 'light';
    final restored = await AppearanceController.load(store);
    final container = ProviderContainer(overrides: [
      appearanceControllerProvider.overrideWith((ref) => restored),
    ]);
    expect(container.read(appearanceControllerProvider).preference,
        AppearancePreference.light);
    expect(store.reads, 1);
    expect(store.writes, isEmpty);
    container.dispose();

    final unused = _Store();
    final inert = ProviderContainer(
        overrides: [appearanceStoreProvider.overrideWithValue(unused)]);
    expect(inert.read(appearanceControllerProvider).restored, isFalse);
    expect(unused.reads, 0);
    expect(unused.writes, isEmpty);
    inert.dispose();
  });

  test('read failure is explicit with safe dark startup and explicit retry',
      () async {
    final store = _Store()..failRead = true;
    final controller = await AppearanceController.load(store);
    addTearDown(controller.dispose);
    expect(controller.preference, AppearancePreference.dark);
    expect(controller.failure, AppearanceFailure.read);
    expect(controller.lastConfirmedPreference, isNull);
    expect(controller.restored, isTrue);
    expect(store.reads, 1);
    store
      ..failRead = false
      ..value = 'system';
    await controller.restore();
    expect(controller.preference, AppearancePreference.system);
    expect(controller.failure, isNull);
    expect(store.writes, isEmpty);
  });

  for (final throws in [false, true]) {
    test(
        'write ${throws ? 'exception' : 'false'} never claims success or retries automatically',
        () async {
      final store = _Store()..value = 'dark';
      final controller = await AppearanceController.load(store);
      addTearDown(controller.dispose);
      store
        ..failWrite = true
        ..throwWrite = throws;
      await controller.select(AppearancePreference.light);
      expect(controller.preference, AppearancePreference.dark);
      expect(controller.lastConfirmedPreference, AppearancePreference.dark);
      expect(controller.failure, AppearanceFailure.write);
      expect(controller.isBusy, isFalse);
      expect(store.writes, [AppearancePreference.light]);
      store
        ..failWrite = false
        ..throwWrite = false;
      await controller.select(AppearancePreference.system);
      expect(controller.failure, isNull);
      expect(controller.preference, AppearancePreference.system);
    });
  }

  test(
      'rapid changes are serialized and the latest choice wins with no redundant write',
      () async {
    final gate = Completer<bool>();
    final store = _Store()
      ..value = 'dark'
      ..gate = gate;
    final controller = await AppearanceController.load(store);
    addTearDown(controller.dispose);
    final first = controller.select(AppearancePreference.light);
    final second = controller.select(AppearancePreference.system);
    final third = controller.select(AppearancePreference.system);
    await Future<void>.delayed(Duration.zero);
    expect(store.writes, [AppearancePreference.light]);
    expect(controller.preference, AppearancePreference.dark);
    expect(controller.isBusy, isTrue);
    gate.complete(true);
    await Future.wait([first, second, third]);
    expect(store.writes,
        [AppearancePreference.light, AppearancePreference.system]);
    expect(store.value, 'system');
    expect(controller.preference, AppearancePreference.system);
    expect(controller.isBusy, isFalse);
  });

  test('a failed queued write does not block a newer choice', () async {
    final gate = Completer<bool>();
    final store = _Store()..gate = gate;
    final controller = AppearanceController(store);
    addTearDown(controller.dispose);
    final first = controller.select(AppearancePreference.light);
    final second = controller.select(AppearancePreference.dark);
    gate.complete(false);
    await Future.wait([first, second]);
    expect(store.value, 'dark');
    expect(controller.failure, isNull);
    expect(controller.lastConfirmedPreference, AppearancePreference.dark);
  });

  test(
      'in-flight writes finish in order after disposal without notifying disposed listeners',
      () async {
    final gate = Completer<bool>();
    final store = _Store()..gate = gate;
    final controller = AppearanceController(store);
    final first = controller.select(AppearancePreference.light);
    final second = controller.select(AppearancePreference.system);
    controller.dispose();
    gate.complete(true);
    await Future.wait([first, second]);
    expect(store.value, 'system');
    await expectLater(
        controller.select(AppearancePreference.dark), throwsStateError);
  });

  test(
      'appearance writes preserve prayer settings and all unrelated keys byte for byte',
      () async {
    const prayer =
        '{"methodOverride":"muslimWorldLeague","asrSchool":"hanafi","minuteOffsets":{"fajr":12}}';
    const original = <String, Object>{
      PrayerCalculationSettingsRepository.key: prayer,
      'manual_location_snapshot_v1': '{"city":"Istanbul"}',
      'adhan_voice': 'keep',
      'reminder': true,
    };
    SharedPreferences.setMockInitialValues(original);
    final controller =
        await AppearanceController.load(SharedPreferencesAppearanceStore());
    addTearDown(controller.dispose);
    for (final choice in AppearancePreference.values) {
      await controller.select(choice);
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(),
        {...original.keys, SharedPreferencesAppearanceStore.key});
    for (final entry in original.entries) {
      expect(prefs.get(entry.key), entry.value);
    }
    expect(prefs.get(SharedPreferencesAppearanceStore.key), 'system');
  });
}
