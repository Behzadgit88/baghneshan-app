import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

enum GpsStatus { unknown, ok, serviceDisabled, denied, deniedForever }

class GpsFix {
  final double lat;
  final double lng;
  final double accuracy;
  final double heading; // جهت حرکت GPS، ممکن است معتبر نباشد
  final double speed;
  final DateTime time;
  const GpsFix(this.lat, this.lng, this.accuracy, this.heading, this.speed, this.time);
}

/// دریافت زنده موقعیت از GPS واقعی گوشی.
/// هیچ مختصات جعلی تولید نمی‌شود؛ اگر GPS در دسترس نباشد، وضعیت خطا نمایش داده می‌شود.
class GpsTracker extends ChangeNotifier with WidgetsBindingObserver {
  GpsStatus status = GpsStatus.unknown;
  GpsFix? last;
  final List<GpsFix> _recent = [];
  bool active = false;
  bool stale = false; // مدتی است موقعیت جدید نیامده (مثلاً صرفه‌جویی باتری)

  StreamSubscription<Position>? _sub;
  Timer? _watchdog;
  DateTime? _lastRestart;

  GpsTracker() {
    WidgetsBinding.instance.addObserver(this);
  }

  Future<GpsStatus> checkAndRequest() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      status = GpsStatus.serviceDisabled;
      notifyListeners();
      return status;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      status = GpsStatus.deniedForever;
    } else if (perm == LocationPermission.denied) {
      status = GpsStatus.denied;
    } else {
      status = GpsStatus.ok;
    }
    notifyListeners();
    return status;
  }

  Future<void> start() async {
    active = true;
    final s = await checkAndRequest();
    if (s != GpsStatus.ok) return;
    await _subscribe();
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) => _check());
  }

  Future<void> _subscribe() async {
    await _sub?.cancel();
    _lastRestart = DateTime.now();
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) {
        final fix = GpsFix(pos.latitude, pos.longitude, pos.accuracy,
            pos.heading, pos.speed, DateTime.now());
        last = fix;
        stale = false;
        _recent.add(fix);
        if (_recent.length > 12) _recent.removeAt(0);
        notifyListeners();
      },
      onError: (Object e) {
        stale = true;
        notifyListeners();
      },
      cancelOnError: false,
    );
  }

  void _check() {
    if (!active) return;
    final l = last;
    final ref = l?.time ?? _lastRestart;
    if (ref == null) return;
    final age = DateTime.now().difference(ref).inSeconds;
    if (age > 8 && !stale) {
      stale = true;
      notifyListeners();
    }
    // اگر مدتی موقعیت نیامد، اشتراک را دوباره برقرار کن
    if (age > 15 &&
        (_lastRestart == null ||
            DateTime.now().difference(_lastRestart!).inSeconds > 15)) {
      _subscribe();
    }
  }

  Future<void> stop() async {
    active = false;
    _watchdog?.cancel();
    _watchdog = null;
    await _sub?.cancel();
    _sub = null;
  }

  /// میانگین قرائت‌های چند ثانیه اخیر برای ثبت گوشه (نویز GPS را کم می‌کند).
  /// null یعنی هنوز هیچ موقعیت واقعی دریافت نشده است.
  GpsFix? averagedRecent({Duration window = const Duration(seconds: 5)}) {
    if (_recent.isEmpty) return null;
    final now = DateTime.now();
    var pts = _recent.where((f) => now.difference(f.time) <= window).toList();
    if (pts.isEmpty) pts = [_recent.last];
    double la = 0, lo = 0, ac = 0;
    for (final f in pts) {
      la += f.lat;
      lo += f.lng;
      ac += f.accuracy;
    }
    final n = pts.length;
    return GpsFix(la / n, lo / n, ac / n, pts.last.heading, pts.last.speed, now);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && active) {
      // بعد از بازگشت به برنامه، دوباره وضعیت و جریان GPS را بررسی کن
      checkAndRequest().then((s) {
        if (s == GpsStatus.ok) _subscribe();
      });
    }
  }

  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
  Future<void> openAppSettings() => Geolocator.openAppSettings();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchdog?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

String gpsStatusMessage(GpsStatus s) {
  switch (s) {
    case GpsStatus.serviceDisabled:
      return 'GPS (موقعیت مکانی) گوشی خاموش است. آن را روشن کنید.';
    case GpsStatus.denied:
      return 'اجازه دسترسی به موقعیت داده نشد. بدون آن برنامه نمی‌تواند کار کند.';
    case GpsStatus.deniedForever:
      return 'دسترسی به موقعیت برای همیشه رد شده است. از تنظیمات گوشی آن را فعال کنید.';
    case GpsStatus.ok:
      return 'GPS آماده است.';
    case GpsStatus.unknown:
      return 'در حال بررسی GPS…';
  }
}
