import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('launcher activity does not wake or bypass the lock screen', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final activity =
        manifest.split('<activity').last.split('</activity>').first;

    expect(activity, isNot(contains('android:showWhenLocked')));
    expect(activity, isNot(contains('android:turnScreenOn')));
    expect(manifest, contains('ScheduledNotificationReceiver'));
    expect(manifest, contains('ScheduledNotificationBootReceiver'));
  });

  test('legacy and modern backups exclude precise location preferences', () {
    final legacy = File('android/app/src/main/res/xml/backup_rules.xml')
        .readAsStringSync();
    final modern =
        File('android/app/src/main/res/xml/data_extraction_rules.xml')
            .readAsStringSync();

    expect(legacy, contains('domain="sharedpref"'));
    expect(legacy, contains('path="FlutterSharedPreferences.xml"'));
    expect(modern, contains('<cloud-backup>'));
    expect(modern, contains('<device-transfer>'));
    expect(modern, contains('path="FlutterSharedPreferences.xml"'));
  });

  test('native launch uses approved splash art and Solar Precision colors', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final adaptiveIcon =
        File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
            .readAsStringSync();
    final monochrome =
        File('android/app/src/main/res/drawable/ic_launcher_monochrome.xml')
            .readAsStringSync();
    final androidSplash =
        File('android/app/src/main/res/drawable/launch_background.xml')
            .readAsStringSync();
    final iosSplash = File('ios/Runner/Base.lproj/LaunchScreen.storyboard')
        .readAsStringSync();
    final notificationService =
        File('lib/data/services/notification_service.dart').readAsStringSync();

    expect(pubspec, contains('color: "#F3F5F9"'));
    expect(pubspec, contains('color_dark: "#0E1721"'));
    expect(pubspec, contains('image: assets/splash/salat-splash-light.png'));
    expect(pubspec, contains('image_dark: assets/splash/salat-splash-dark.png'));
    expect(pubspec, contains('assets/splash/android12-splash-light.png'));
    expect(pubspec, contains('assets/splash/android12-splash-dark.png'));
    expect(pubspec, contains('image_path: "assets/images/icon.png"'));

    expect(androidSplash, contains('@drawable/splash'));
    expect(iosSplash, contains('image="LaunchImage"'));
    expect(iosSplash, contains('contentMode="scaleAspectFit"'));
    expect(iosSplash, contains('constant="104"'));
    expect(iosSplash, contains('red="0.95294118" green="0.96078431"'));
    expect(adaptiveIcon, contains('<monochrome'));
    expect(monochrome, contains('android:pathData'));
    expect(
        notificationService,
        contains(
            "AndroidInitializationSettings('@drawable/ic_launcher_monochrome')"));
    expect(File('assets/images/icon.png').existsSync(), isTrue);
  });
}
