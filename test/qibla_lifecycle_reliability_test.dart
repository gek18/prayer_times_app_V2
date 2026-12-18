import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prayer_times_app/core/theme/salat_theme.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/qubla_finder.dart';

class _StreamProbe {
  _StreamProbe() {
    controller = StreamController<QiblahDirection>.broadcast(
      sync: true,
      onListen: () {
        listeners++;
        active++;
        if (active > maximumActive) maximumActive = active;
      },
      onCancel: () {
        cancellations++;
        active--;
      },
    );
  }

  late final StreamController<QiblahDirection> controller;
  int listeners = 0;
  int cancellations = 0;
  int active = 0;
  int maximumActive = 0;
}

class _StatusTrackingController extends AnimationController {
  _StatusTrackingController(TickerProvider vsync)
      : super(vsync: vsync, duration: const Duration(milliseconds: 250));

  int statusListenerCount = 0;

  @override
  void addStatusListener(AnimationStatusListener listener) {
    statusListenerCount++;
    super.addStatusListener(listener);
  }

  @override
  void removeStatusListener(AnimationStatusListener listener) {
    statusListenerCount--;
    super.removeStatusListener(listener);
  }
}

Widget _app(QiblaFinder page,
        {ThemeData? theme, Locale locale = const Locale('ar')}) =>
    RepaintBoundary(
      key: const ValueKey<String>('qibla-capture-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: theme ?? SalatTheme.dark(),
        home: page,
      ),
    );

Future<void> _pumpFrames(WidgetTester tester, [int count = 4]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _emit(
  WidgetTester tester,
  StreamController<QiblahDirection> stream,
  double direction, [
  int count = 1,
]) async {
  for (var i = 0; i < count; i++) {
    stream.add(QiblahDirection(direction, 0, 0));
  }
  await tester.pump(const Duration(milliseconds: 16));
  await tester.idle();
}

Future<void> _capture(
  WidgetTester tester,
  String directory,
  String name,
) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('qibla-capture-root')),
  );
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      if (data == null) throw StateError('Qibla screenshot returned no bytes.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  expect(bytes, isNotNull);
  await tester.runAsync(() => File('$directory${Platform.pathSeparator}$name')
      .writeAsBytes(bytes!, flush: true));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final screenshotDirectory =
      Platform.environment['SALAT_QIBLA_SCREENSHOT_DIR'];

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  if (screenshotDirectory != null) {
    setUpAll(() async {
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
      await GoogleFonts.pendingFonts([
        GoogleFonts.tajawal(fontWeight: FontWeight.w400),
        GoogleFonts.tajawal(fontWeight: FontWeight.w700),
      ]);
    });
  }

  testWidgets(
      'D05 alignment messages and pulse follow entry and exit in both themes',
      (tester) async {
    final hapticCalls = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        hapticCalls.add(call.arguments);
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    for (final appearance in [
      ('dark', SalatTheme.dark()),
      ('light', SalatTheme.light()),
    ]) {
      final probe = _StreamProbe();
      await tester.pumpWidget(_app(
          QiblaFinder(
            requestLocationPermission: () async => true,
            sensorSupported: true,
            directionStream: probe.controller.stream,
          ),
          theme: appearance.$2));
      await _pumpFrames(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(QiblaFinder)));

      await _emit(tester, probe.controller, 90, 20);
      expect(find.text(l10n.qiblaPointTowardArrow), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('qibla-alignment-pulse')),
          findsNothing);
      if (screenshotDirectory != null) {
        await tester.runAsync(
            () => Directory(screenshotDirectory).create(recursive: true));
        await _capture(tester, screenshotDirectory,
            '${appearance.$1}-qibla-unaligned.png');
      }
      final hapticsBeforeEntry = hapticCalls.length;
      await _emit(tester, probe.controller, 0, 100);
      expect(hapticCalls.length - hapticsBeforeEntry, 1,
          reason: 'entering alignment triggers one medium impact');
      expect(find.text(l10n.qiblaAligned), findsOneWidget);
      expect(find.text('0°'), findsOneWidget);
      expect(find.text(l10n.qiblaHoldSteady), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('qibla-alignment-pulse')),
          findsOneWidget);
      expect(hapticCalls, everyElement('HapticFeedbackType.mediumImpact'));

      await _emit(tester, probe.controller, 0, 25);
      expect(hapticCalls.length, hapticsBeforeEntry + 1,
          reason: 'stable alignment must not repeat entry haptics');
      await _emit(tester, probe.controller, 180, 130);
      expect(find.text(l10n.qiblaPointTowardArrow), findsOneWidget);
      expect(find.text(l10n.qiblaCalibrate), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('qibla-alignment-pulse')),
          findsNothing);
      expect(hapticCalls.length, hapticsBeforeEntry + 1,
          reason: 'leaving alignment does not trigger entry haptics');
      final hapticsBeforeReentry = hapticCalls.length;
      await _emit(tester, probe.controller, 0, 130);
      expect(find.text(l10n.qiblaAligned), findsOneWidget);
      expect(hapticCalls.length - hapticsBeforeReentry, 1);

      if (screenshotDirectory != null) {
        await tester.runAsync(
            () => Directory(screenshotDirectory).create(recursive: true));
        await _capture(
            tester, screenshotDirectory, '${appearance.$1}-qibla-aligned.png');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await probe.controller.close();
      expect(probe.cancellations, 1);
      expect(probe.active, 0);
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('south Qibla stays opposite north and wraps across zero',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final probe = _StreamProbe();
    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: () async => true,
      sensorSupported: true,
      directionStream: probe.controller.stream,
    )));
    await _pumpFrames(tester);
    Future<void> face(double heading) async {
      probe.controller.add(QiblahDirection(heading + 180, heading, 180));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    double angle(String key) {
      final matrix =
          tester.widget<Transform>(find.byKey(ValueKey(key))).transform;
      return math.atan2(matrix.entry(1, 0), matrix.entry(0, 0)) * 180 / math.pi;
    }

    final l10n = AppLocalizations.of(tester.element(find.byType(QiblaFinder)));
    await face(135);
    expect(angle('qibla-dial-rotation'), closeTo(-135, 0.01));
    expect(angle('qibla-needle-rotation'), closeTo(45, 0.01));
    expect(find.text(l10n.qiblaTurnRight(45)), findsOneWidget);
    if (screenshotDirectory != null) {
      await tester.runAsync(
          () => Directory(screenshotDirectory).create(recursive: true));
      await _capture(tester, screenshotDirectory, 'south-turn.png');
    }
    await face(225);
    expect(find.text(l10n.qiblaTurnLeft(45)), findsOneWidget);
    await face(179);
    probe.controller.add(const QiblahDirection(361, 181, 180));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(angle('qibla-needle-rotation').abs(), lessThanOrEqualTo(1.01));
    expect(angle('qibla-dial-rotation').abs(), greaterThan(178));
    await face(180);
    expect(find.text('0°'), findsOneWidget);
    expect(find.text(l10n.qiblaAligned), findsOneWidget);
    if (screenshotDirectory != null) {
      await _capture(tester, screenshotDirectory, 'south-aligned.png');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await probe.controller.close();
  });

  testWidgets(
      'D01 thousands of sensor events retain one status listener and animate needle',
      (tester) async {
    final probe = _StreamProbe();
    late _StatusTrackingController controller;
    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: () async => true,
      sensorSupported: true,
      directionStream: probe.controller.stream,
      rotationControllerBuilder: (vsync) =>
          controller = _StatusTrackingController(vsync),
    )));
    await _pumpFrames(tester);
    expect(controller.statusListenerCount, 1,
        reason: 'the screen owns one reusable rotation curve');

    await _emit(tester, probe.controller, 60, 2500);
    expect(controller.statusListenerCount, 1,
        reason: 'sensor events must not add persistent controller listeners');
    await tester.pump(const Duration(milliseconds: 260));
    final needle = tester.widget<Transform>(
      find.byKey(const ValueKey<String>('qibla-needle-rotation')),
    );
    final rotation = math.atan2(
      needle.transform.entry(1, 0),
      needle.transform.entry(0, 0),
    );
    expect(rotation, closeTo(-math.pi / 3, 0.001));

    await _emit(tester, probe.controller, 180);
    expect(controller.isAnimating, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(controller.statusListenerCount, 0,
        reason: 'dispose releases the reusable curve before the controller');
    probe.controller.add(const QiblahDirection(0, 0, 0));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await probe.controller.close();
    expect(probe.cancellations, 1);
  });

  testWidgets(
      'D02 permission completing after disposal starts no sensor check or subscription',
      (tester) async {
    final permission = Completer<bool>();
    final probe = _StreamProbe();
    var sensorChecks = 0;
    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: () => permission.future,
      sensorSupported: true,
      directionStream: probe.controller.stream,
      sensorSupportCheck: () async {
        sensorChecks++;
        return true;
      },
    )));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    permission.complete(true);
    await _pumpFrames(tester);
    expect(sensorChecks, 0);
    expect(probe.listeners, 0);
    expect(tester.takeException(), isNull);
    await probe.controller.close();
  });

  for (final outcome in ['true', 'false', 'throw']) {
    testWidgets(
        'D02 sensor support $outcome completing after disposal is inert',
        (tester) async {
      final support = Completer<bool?>();
      final probe = _StreamProbe();
      var checks = 0;
      await tester.pumpWidget(_app(QiblaFinder(
        requestLocationPermission: () async => true,
        directionStream: probe.controller.stream,
        sensorSupportCheck: () {
          checks++;
          return support.future;
        },
      )));
      await _pumpFrames(tester);
      expect(checks, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      if (outcome == 'throw') {
        support.completeError(StateError('late sensor support failure'));
      } else {
        support.complete(outcome == 'true');
      }
      await _pumpFrames(tester);
      expect(probe.listeners, 0);
      expect(tester.takeException(), isNull);
      await probe.controller.close();
    });
  }

  testWidgets('D02 mounted sensor support failure shows recoverable error',
      (tester) async {
    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: () async => true,
      directionStream: const Stream<QiblahDirection>.empty(),
      sensorSupportCheck: () async => throw StateError('native support failed'),
    )));
    await _pumpFrames(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(QiblaFinder)));
    expect(find.text(l10n.qiblaSensorFailure), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('qibla-retry')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('permanently denied Qibla location offers app settings',
      (tester) async {
    var settingsOpens = 0;
    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: () async => false,
      permissionPermanentlyDenied: true,
      sensorSupported: true,
      openAppSettings: () async {
        settingsOpens++;
        return true;
      },
    )));
    await _pumpFrames(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(QiblaFinder)));
    expect(find.text(l10n.qiblaPermissionPermanentlyDenied), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('qibla-open-settings')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('qibla-retry')), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('qibla-open-settings')));
    await _pumpFrames(tester);
    expect(settingsOpens, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled location services offers its own settings recovery',
      (tester) async {
    var settingsOpens = 0;
    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: () async => true,
      locationServicesEnabled: false,
      openLocationSettings: () async {
        settingsOpens++;
        return true;
      },
    )));
    await _pumpFrames(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(QiblaFinder)));
    expect(find.text(l10n.qiblaLocationServicesDisabled), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('qibla-open-settings')));
    await _pumpFrames(tester);
    expect(settingsOpens, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'D02 overlapping retries and recovery keep one active subscription',
      (tester) async {
    final permissionRetry = Completer<bool>();
    final probe = _StreamProbe();
    var permissionCalls = 0;
    Future<bool> request() {
      permissionCalls++;
      if (permissionCalls == 1) return Future<bool>.value(false);
      return permissionRetry.future;
    }

    await tester.pumpWidget(_app(QiblaFinder(
      requestLocationPermission: request,
      sensorSupported: true,
      directionStream: probe.controller.stream,
    )));
    await _pumpFrames(tester);
    expect(find.byKey(const ValueKey<String>('qibla-retry')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('qibla-retry')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('qibla-retry')));
    await tester.pump();
    expect(permissionCalls, 2,
        reason: 'the in-flight retry is shared instead of started twice');
    permissionRetry.complete(true);
    await _pumpFrames(tester);
    expect(probe.active, 1);
    expect(probe.maximumActive, 1);
    expect(probe.listeners, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await probe.controller.close();
    expect(probe.cancellations, 1);
    expect(probe.active, 0);
    expect(tester.takeException(), isNull);
  });

  if (screenshotDirectory == null || screenshotDirectory.isEmpty) {
    test(
        'Qibla screenshot capture is opt-in through SALAT_QIBLA_SCREENSHOT_DIR',
        () {});
  }
}
