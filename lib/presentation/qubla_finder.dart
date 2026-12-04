import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

class QiblaFinder extends StatefulWidget {
  const QiblaFinder({
    super.key,
    @visibleForTesting this.requestLocationPermission,
    @visibleForTesting this.directionStream,
    @visibleForTesting this.sensorSupported,
    @visibleForTesting this.sensorSupportCheck,
    @visibleForTesting this.rotationControllerBuilder,
    @visibleForTesting this.openAppSettings,
    @visibleForTesting this.openLocationSettings,
    @visibleForTesting this.locationServicesEnabled,
    @visibleForTesting this.permissionPermanentlyDenied,
    this.waitForNotificationPermissionFlow,
    this.dialogCoordinator,
  });

  @visibleForTesting
  final Future<bool> Function()? requestLocationPermission;

  @visibleForTesting
  final Stream<QiblahDirection>? directionStream;

  @visibleForTesting
  final bool? sensorSupported;

  @visibleForTesting
  final Future<bool?> Function()? sensorSupportCheck;

  @visibleForTesting
  final AnimationController Function(TickerProvider vsync)?
      rotationControllerBuilder;

  @visibleForTesting
  final Future<bool> Function()? openAppSettings;

  @visibleForTesting
  final Future<bool> Function()? openLocationSettings;

  @visibleForTesting
  final bool? locationServicesEnabled;

  @visibleForTesting
  final bool? permissionPermanentlyDenied;

  final Future<void> Function()? waitForNotificationPermissionFlow;

  final NativeDialogCoordinator? dialogCoordinator;

  @override
  State<QiblaFinder> createState() => _QiblaFinderState();
}

class _QiblaFinderState extends State<QiblaFinder>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  StreamSubscription<QiblahDirection>? _subscription;
  bool _locationGranted = false;
  bool _sensorSupported = true;
  bool _streamReady = false;
  bool _permissionRequestFailed = false;
  bool _permissionPermanentlyDenied = false;
  bool _locationServicesDisabled = false;
  bool _sensorStreamFailed = false;
  Future<void>? _initialization;
  int _initializationGeneration = 0;
  late TargetPlatform _platform;
  late final NativeDialogCoordinator _dialogCoordinator;

  double _angle = 0;
  double _smoothedAngle = 0;
  final List<double> _window = [];

  static const double _alpha = 0.15;
  static const int _medianWindowSize = 7;
  static const double toleranceDeg = 3;

  late AnimationController _rotateCtrl;
  late CurvedAnimation _rotationCurve;
  late Animation<double> _rotationAnim;
  double _prevRad = 0;

  late AnimationController _pulseCtrl;
  late CurvedAnimation _pulseCurve;
  late Animation<double> _pulseScale;
  late Animation<double> _pulseOpacity;

  bool _alignedPreviously = false;
  bool _aligned = false;

  @override
  void initState() {
    super.initState();
    _dialogCoordinator = widget.dialogCoordinator ?? NativeDialogCoordinator();
    WidgetsBinding.instance.addObserver(this);

    _rotateCtrl = widget.rotationControllerBuilder?.call(this) ??
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 250),
        );
    _rotationCurve = CurvedAnimation(
      parent: _rotateCtrl,
      curve: Curves.easeOut,
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _pulseCurve = CurvedAnimation(
      parent: _pulseCtrl,
      curve: Curves.easeInOut,
    );
    _pulseScale = Tween<double>(
      begin: 0.85,
      end: 1.15,
    ).animate(_pulseCurve);

    _pulseOpacity = Tween<double>(
      begin: 0.25,
      end: 0.75,
    ).animate(_pulseCurve);

    _initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_initialize(requestIfNeeded: false));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _platform = Theme.of(context).platform;
  }

  bool _isCurrentInitialization(int generation) =>
      mounted && generation == _initializationGeneration;

  Future<void> _requestPermissions(
    int generation, {
    required bool requestIfNeeded,
  }) async {
    try {
      final injectedRequest = widget.requestLocationPermission;
      final servicesEnabled = widget.locationServicesEnabled ??
          (injectedRequest != null ||
              await Geolocator.isLocationServiceEnabled());
      if (!servicesEnabled) {
        if (!_isCurrentInitialization(generation)) return;
        setState(() {
          _locationServicesDisabled = true;
          _locationGranted = false;
          _permissionRequestFailed = false;
          _permissionPermanentlyDenied = false;
        });
        return;
      }

      final PermissionStatus status;
      if (injectedRequest == null) {
        var current = await Permission.locationWhenInUse.status;
        if (!current.isGranted &&
            requestIfNeeded &&
            !current.isPermanentlyDenied) {
          current = await _dialogCoordinator.run(
            Permission.locationWhenInUse.request,
          );
        }
        status = current;
      } else {
        final granted = await injectedRequest();
        if (!_isCurrentInitialization(generation)) return;
        setState(() {
          _locationServicesDisabled = false;
          _locationGranted = granted;
          _permissionRequestFailed = false;
          _permissionPermanentlyDenied =
              widget.permissionPermanentlyDenied == true;
        });
        return;
      }
      if (!_isCurrentInitialization(generation)) return;
      setState(() {
        _locationServicesDisabled = false;
        _locationGranted = status.isGranted;
        _permissionRequestFailed = false;
        _permissionPermanentlyDenied = status.isPermanentlyDenied;
      });
    } catch (_) {
      if (!_isCurrentInitialization(generation)) return;
      setState(() {
        _locationGranted = false;
        _permissionRequestFailed = true;
        _permissionPermanentlyDenied = false;
      });
    }
  }

  Future<void> _initialize({bool requestIfNeeded = true}) {
    final active = _initialization;
    if (active != null) return active;

    final generation = ++_initializationGeneration;
    final attempt =
        _initializeAttempt(generation, requestIfNeeded: requestIfNeeded);
    late final Future<void> coordinated;
    coordinated = attempt.whenComplete(() {
      if (identical(_initialization, coordinated)) _initialization = null;
    });
    _initialization = coordinated;
    return coordinated;
  }

  Future<void> _initializeAttempt(
    int generation, {
    required bool requestIfNeeded,
  }) async {
    _sensorStreamFailed = false;
    await widget.waitForNotificationPermissionFlow?.call();
    if (!_isCurrentInitialization(generation)) return;
    await _requestPermissions(generation, requestIfNeeded: requestIfNeeded);
    if (!_isCurrentInitialization(generation)) return;
    if (!_locationGranted) {
      setState(() {});
      return;
    }

    try {
      bool? supported;
      final supportCheck = widget.sensorSupportCheck;
      if (supportCheck != null) {
        supported = await supportCheck();
      } else if (widget.sensorSupported != null) {
        supported = widget.sensorSupported;
      } else if (widget.directionStream == null &&
          _platform == TargetPlatform.android) {
        supported = await FlutterQiblah.androidDeviceSensorSupport();
      } else {
        supported = true;
      }
      if (!_isCurrentInitialization(generation)) return;

      _sensorSupported = supported ?? true;
      if (_sensorSupported) {
        await _listenQiblah(widget.directionStream, generation);
      } else if (_isCurrentInitialization(generation)) {
        setState(() {});
      }
    } catch (_) {
      if (!_isCurrentInitialization(generation)) return;
      setState(() => _sensorStreamFailed = true);
    }
  }

  Future<void> _listenQiblah(
    Stream<QiblahDirection>? directionStream,
    int generation,
  ) async {
    final previous = _subscription;
    _subscription = null;
    await previous?.cancel();
    if (!_isCurrentInitialization(generation)) return;

    _subscription = (directionStream ?? FlutterQiblah.qiblahStream).listen(
      (q) {
        if (!_isCurrentInitialization(generation)) return;
        double raw = (q.qiblah % 360 + 360) % 360;

        if (raw.isNaN) return;

        _smoothedAngle = _smoothedAngle == 0
            ? raw
            : _smoothedAngle + _alpha * (raw - _smoothedAngle);

        _window.add(_smoothedAngle);
        if (_window.length > _medianWindowSize) _window.removeAt(0);
        final sorted = [..._window]..sort();
        _angle = sorted[sorted.length ~/ 2];

        _animateNeedle();

        final aligned = _isAligned(_angle, toleranceDeg);
        final alignmentChanged = aligned != _aligned;
        _aligned = aligned;

        if (aligned && !_alignedPreviously) {
          HapticFeedback.mediumImpact();
        }

        _alignedPreviously = aligned;
        if (!_streamReady || alignmentChanged) {
          setState(() => _streamReady = true);
        }
      },
      onError: (Object _) {
        if (_isCurrentInitialization(generation)) {
          setState(() => _sensorStreamFailed = true);
        }
      },
      onDone: () {
        if (_isCurrentInitialization(generation) && !_streamReady) {
          setState(() => _sensorStreamFailed = true);
        }
      },
    );
  }

  void _animateNeedle() {
    final targetRad = -_angle * pi / 180;

    _rotationAnim = Tween<double>(
      begin: _prevRad,
      end: targetRad,
    ).animate(_rotationCurve);

    _rotateCtrl.forward(from: 0);
    _prevRad = targetRad;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _initializationGeneration++;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    _rotationCurve.dispose();
    _rotateCtrl.dispose();
    _pulseCurve.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final style = GoogleFonts.tajawal(
      color: tokens.palette.text,
      fontWeight: FontWeight.bold,
      fontSize: 20,
    );

    return Scaffold(
      backgroundColor: tokens.palette.background,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).qiblaTitle, style: style),
        centerTitle: true,
        backgroundColor: tokens.palette.background,
        foregroundColor: tokens.palette.text,
        elevation: 0,
      ),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context);
    if (_locationServicesDisabled) {
      return _buildHint(
        l10n.qiblaLocationServicesDisabled,
        onRetry: _initialize,
        onOpenSettings: _openLocationSettings,
        settingsLabel: l10n.qiblaOpenLocationSettings,
      );
    }
    if (!_locationGranted) {
      return _buildHint(
        _permissionPermanentlyDenied
            ? l10n.qiblaPermissionPermanentlyDenied
            : _permissionRequestFailed
                ? l10n.qiblaPermissionFailure
                : l10n.qiblaPermissionRequired,
        onRetry: _permissionPermanentlyDenied ? null : _initialize,
        onOpenSettings: _permissionPermanentlyDenied ? _openAppSettings : null,
        settingsLabel: l10n.qiblaOpenAppSettings,
      );
    }
    if (!_sensorSupported) {
      return _buildHint(l10n.qiblaSensorUnsupported);
    }
    if (_sensorStreamFailed) {
      return _buildHint(l10n.qiblaSensorFailure, onRetry: _initialize);
    }
    if (!_streamReady) {
      return Center(
        child: Semantics(
          label: l10n.qiblaLoading,
          child: CircularProgressIndicator(
            key: const ValueKey<String>('qibla-loading'),
            color: context.salatTokens.palette.accentText,
          ),
        ),
      );
    }
    return _buildCompassUI();
  }

  Future<void> _openAppSettings() async {
    final open = widget.openAppSettings;
    if (open != null) {
      await open();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  Future<void> _openLocationSettings() async {
    final open = widget.openLocationSettings;
    if (open != null) {
      await open();
    } else {
      await Geolocator.openLocationSettings();
    }
  }

  Widget _buildHint(
    String text, {
    VoidCallback? onRetry,
    VoidCallback? onOpenSettings,
    String? settingsLabel,
  }) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.info_outline,
                color: tokens.palette.accentText, size: 56),
            SizedBox(height: tokens.space4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: GoogleFonts.tajawal(
                color: tokens.palette.text,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: tokens.space5),
            if (onRetry != null)
              ElevatedButton(
                key: const ValueKey<String>('qibla-retry'),
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.palette.accentText,
                  foregroundColor: tokens.palette.accentContent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  l10n.qiblaRetry,
                  style: GoogleFonts.tajawal(
                    color: tokens.palette.accentContent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            if (onOpenSettings != null) ...[
              SizedBox(height: tokens.space2),
              ElevatedButton(
                key: const ValueKey<String>('qibla-open-settings'),
                onPressed: onOpenSettings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.palette.surface,
                  foregroundColor: tokens.palette.text,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  settingsLabel ?? l10n.qiblaOpenAppSettings,
                  style: GoogleFonts.tajawal(
                    color: tokens.palette.text,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompassUI() {
    final size = MediaQuery.of(context).size;
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    final compassSize = min(size.width * 0.78, 330.0);
    final aligned = _aligned;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.all(tokens.space4),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - tokens.space8)
                .clamp(0, double.infinity),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  key: const ValueKey<String>('qibla-artwork-surface'),
                  padding: EdgeInsets.all(tokens.space4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(tokens.radiusHero),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF0F2027),
                        Color(0xFF203A43),
                        Color(0xFF2C5364),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    border: Border.all(color: tokens.palette.outline),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.palette.shadow,
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _rotateCtrl,
                      builder: (_, child) => Transform.rotate(
                        key: const ValueKey<String>('qibla-needle-rotation'),
                        angle: _rotationAnim.value,
                        alignment: Alignment.center,
                        child: child,
                      ),
                      child: SizedBox.square(
                        dimension: compassSize,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: Size.square(compassSize),
                              painter: _DialPainter(),
                            ),
                            _DialLabel(
                              alignment: Alignment.topCenter,
                              label: 'شمال',
                            ),
                            _DialLabel(
                              alignment: Alignment.centerRight,
                              label: 'شرق',
                            ),
                            _DialLabel(
                              alignment: Alignment.bottomCenter,
                              label: 'جنوب',
                            ),
                            _DialLabel(
                              alignment: Alignment.centerLeft,
                              label: 'غرب',
                            ),
                            Icon(
                              Icons.navigation_rounded,
                              size: compassSize * 0.45,
                              color: Colors.tealAccent,
                            ),
                            if (aligned)
                              AnimatedBuilder(
                                key: const ValueKey<String>(
                                    'qibla-alignment-pulse'),
                                animation: _pulseCtrl,
                                builder: (_, __) => Transform.scale(
                                  scale: _pulseScale.value,
                                  child: Opacity(
                                    opacity: _pulseOpacity.value,
                                    child: Container(
                                      width: compassSize * 0.18,
                                      height: compassSize * 0.18,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: RadialGradient(
                                          colors: [
                                            Colors.tealAccent
                                                .withValues(alpha: 0.8),
                                            Colors.tealAccent
                                                .withValues(alpha: 0.1),
                                          ],
                                          stops: const [0.3, 1],
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.tealAccent
                                                .withValues(alpha: 0.5),
                                            blurRadius: 20,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: tokens.space5),
                Text(
                  aligned ? l10n.qiblaAligned : l10n.qiblaPointTowardArrow,
                  style: GoogleFonts.tajawal(
                    color: tokens.palette.text,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: tokens.space2),
                Text(
                  aligned ? l10n.qiblaHoldSteady : l10n.qiblaCalibrate,
                  style: GoogleFonts.tajawal(
                    color: aligned
                        ? const Color(0xFF69F0AE)
                        : tokens.palette.textSecondary,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isAligned(double deg, double tolerance) {
    final d = (deg % 360 + 360) % 360;
    return d <= tolerance || (360 - d) <= tolerance;
  }
}

class _DialPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 8;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = const LinearGradient(
        colors: [Colors.tealAccent, Colors.cyanAccent],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, ringPaint);

    final tickPaint = Paint()
      ..strokeWidth = 1
      ..color = Colors.white24;

    const ticks = 36;

    for (int i = 0; i < ticks; i++) {
      final a = 2 * pi * i / ticks;
      final p1 = Offset(
        center.dx + (radius - 6) * cos(a),
        center.dy + (radius - 6) * sin(a),
      );
      final p2 = Offset(
        center.dx + radius * cos(a),
        center.dy + radius * sin(a),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

class _DialLabel extends StatelessWidget {
  const _DialLabel({required this.alignment, required this.label});

  final Alignment alignment;
  final String label;

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            label,
            style: GoogleFonts.tajawal(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
        ),
      );
}
