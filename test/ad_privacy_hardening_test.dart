import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android manifest removes ad identifier and Ad Services permissions',
      () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    const permissions = [
      'com.google.android.gms.permission.AD_ID',
      'android.permission.ACCESS_ADSERVICES_AD_ID',
      'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
      'android.permission.ACCESS_ADSERVICES_TOPICS',
    ];

    for (final permission in permissions) {
      expect(
        RegExp(
          '<uses-permission\\s+android:name="$permission"\\s+'
          'tools:node="remove"\\s*/>',
        ).hasMatch(manifest),
        isTrue,
        reason: '$permission must be removed during manifest merging',
      );
    }
  });

  test('Android applies the publisher first-party ID opt-out natively', () {
    final activity = File(
      'android/app/src/main/kotlin/com/example/prayer_times_app/MainActivity.kt',
    ).readAsStringSync();

    expect(
        activity, contains('MobileAds.putPublisherFirstPartyIdEnabled(false)'));
    expect(activity, contains('if (persisted)'));
    expect(activity, contains('privacy_configuration_failed'));
  });

  test('iOS app remains free of ATT prompt declarations', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(infoPlist, isNot(contains('NSUserTrackingUsageDescription')));
  });
}
