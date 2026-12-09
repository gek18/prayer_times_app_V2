import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _audioFiles = <String>[
  'madinah_ima4.caf',
  'basrawi_ima4.caf',
  'khawaj_ima4.caf',
  'aziz_rais_ima4.caf',
  'abdullah_rais_ima4.caf',
  'notification_pixabay_410276_ima4.caf',
];

String _section(String source, String name) {
  final match = RegExp(
    '/\\* Begin $name section \\*/([\\s\\S]*?)/\\* End $name section \\*/',
  ).firstMatch(source);
  expect(match, isNotNull, reason: 'Missing PBX section: $name');
  return match!.group(1)!;
}

void main() {
  group('iOS Runner audio resources', () {
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

    test('all project object identifiers are unique and 24 hexadecimal chars',
        () {
      final ids = RegExp(
        r'^\s*([A-F0-9]+) /\*.*?\*/ = \{',
        multiLine: true,
      ).allMatches(project).map((match) => match.group(1)!).toList();

      expect(ids, isNotEmpty);
      expect(ids.every((id) => RegExp(r'^[A-F0-9]{24}$').hasMatch(id)), isTrue);
      expect(ids.toSet(), hasLength(ids.length));
    });

    test(
        'each CAF has one file reference, build file, Runner group entry and resource phase entry',
        () {
      final fileReferences = _section(project, 'PBXFileReference');
      final buildFiles = _section(project, 'PBXBuildFile');
      final groups = _section(project, 'PBXGroup');
      final resourcePhases = _section(project, 'PBXResourcesBuildPhase');
      final runnerGroup = RegExp(
        r'97C146F01CF9000F007C117D /\* Runner \*/ = \{\s*isa = PBXGroup;([\s\S]*?)\n\t\t\};',
      ).firstMatch(groups)!.group(1)!;
      final runnerResources = RegExp(
        r'97C146EC1CF9000F007C117D /\* Resources \*/ = \{\s*isa = PBXResourcesBuildPhase;([\s\S]*?)\n\t\t\};',
      ).firstMatch(resourcePhases)!.group(1)!;

      for (final name in _audioFiles) {
        final refPattern = RegExp(
          '([A-F0-9]{24}) /\\* $name \\*/ = \\{isa = PBXFileReference;[^}]*path = Resources/$name;',
        );
        final refs = refPattern.allMatches(fileReferences).toList();
        expect(refs, hasLength(1), reason: 'PBXFileReference for $name');
        final fileRefId = refs.single.group(1)!;
        expect(runnerGroup, contains('$fileRefId /* $name */'));

        final buildPattern = RegExp(
          '([A-F0-9]{24}) /\\* $name in Resources \\*/ = \\{isa = PBXBuildFile; fileRef = $fileRefId /\\* $name \\*/; \\};',
        );
        final builds = buildPattern.allMatches(buildFiles).toList();
        expect(builds, hasLength(1), reason: 'PBXBuildFile for $name');
        final buildId = builds.single.group(1)!;
        expect(runnerResources, contains('$buildId /* $name in Resources */'));

        final audio = File('ios/Runner/Resources/$name');
        expect(audio.existsSync(), isTrue);
        expect(audio.readAsBytesSync().take(4),
            orderedEquals([0x63, 0x61, 0x66, 0x66]));
      }
    });

    test('audio files are not bundled as Flutter assets', () {
      expect(File('pubspec.yaml').readAsStringSync(),
          isNot(contains('assets/audio/')));
    });
  });

  group('iOS location permission build configuration', () {
    test('enables only when-in-use permission for permission_handler_apple',
        () {
      final podfile = File('ios/Podfile').readAsStringSync();
      expect(podfile, contains("if target.name == 'permission_handler_apple'"));
      expect(podfile, contains("'PERMISSION_LOCATION=0'"));
      expect(podfile, contains("'PERMISSION_LOCATION_WHENINUSE=1'"));
      expect(podfile, contains("'PERMISSION_LOCATION_ALWAYS=0'"));
      expect(podfile, contains("'PERMISSION_NOTIFICATIONS=1'"));
    });

    test(
        'Info.plist explains foreground location and has no Always request text',
        () {
      final info = File('ios/Runner/Info.plist').readAsStringSync();
      expect(info, contains('<key>NSLocationWhenInUseUsageDescription</key>'));
      expect(
          info,
          contains(
              'نستخدم موقعك أثناء استخدام التطبيق لحساب مواقيت الصلاة وتحديد اتجاه القبلة.'));
      expect(info, contains('<key>NSMotionUsageDescription</key>'));
      expect(info,
          contains('نستخدم مستشعرات الحركة للمساعدة في تحديد اتجاه القبلة.'));
      expect(info, isNot(contains('NSLocationAlwaysUsageDescription')));
      expect(info,
          isNot(contains('NSLocationAlwaysAndWhenInUseUsageDescription')));
    });
  });
}
