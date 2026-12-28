import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/app_state.dart';
import '../core/feedback.dart';
import '../core/geo.dart';
import '../core/gps.dart';
import '../core/models.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';

/// راهنمایی زنده با GPS تا هر نقطه کاشت.
class NavigationScreen extends StatefulWidget {
  final Project project;
  final int? initialTargetId;
  const NavigationScreen({super.key, required this.project, this.initialTargetId});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  final GpsTracker tracker = GpsTracker();
  final ArrivalFeedback feedback = ArrivalFeedback();
  final ValueNotifier<double?> heading = ValueNotifier<double?>(null);
  StreamSubscription<CompassEvent>? _compassSub;
  bool compassAvailable = false;

  bool started = false;
  TreePoint? target;

  // وضعیت تشخیص رسیدن
  int _stableCount = 0;
  DateTime? _stableSince;
  GpsFix? _lastProcessed;
  bool arrived = false; // رسیدن تأیید شده (قفل برای جلوگیری از هشدار تکراری)
  bool arrivedApprox = false;
  double arrivedAccuracy = 0;

  Project get p => widget.project;

  @override
  void initState() {
    super.initState();
    var t = p.treeById(widget.initialTargetId ?? p.currentTargetId);
    if (t == null || t.disabled || (widget.initialTargetId == null && t.planted)) {
      t = p.nextTarget(t?.seq ?? 0);
    }
    target = t;
    tracker.addListener(_onTracker);
  }

  @override
  void dispose() {
    tracker.removeListener(_onTracker);
    _compassSub?.cancel();
    heading.dispose();
    tracker.dispose();
    feedback.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  // ----------------------------- GPS ---------------------------------------

  void _onTracker() {
    if (!mounted) return;
    final f = tracker.last;
    if (started && f != null && target != null && !identical(f, _lastProcessed)) {
      _lastProcessed = f;
      _evaluate(f);
    }
    setState(() {});
  }

  void _resetArrival() {
    _stableCount = 0;
    _stableSince = null;
    arrived = false;
    arrivedApprox = false;
    arrivedAccuracy = 0;
  }

  /// منطق رسیدن:
  /// - اگر خطای GPS ≤ شعاع دقیق: آستانه = شعاع دقیق.
  /// - اگر خطای GPS بین شعاع دقیق و شعاع تقریبی: آستانه = شعاع تقریبی و رسیدن «تقریبی» است.
  /// - اگر خطای GPS از شعاع تقریبی بیشتر باشد: هرگز رسیدن تأیید نمی‌شود.
  /// - رسیدن فقط پس از ۳ قرائت پیاپی و حدود ۲ ثانیه پایدار تأیید می‌شود.
  void _evaluate(GpsFix f) {
    if (arrived) return; // هشدار تکراری ممنوع
    final t = target!;
    final s = p.settings;
    final r1 = s.arrivalRadius;
    final r2 = math.max(s.fallbackRadius, r1);
    final dist = haversine(f.lat, f.lng, t.lat, t.lng);
    final precise = f.accuracy <= r1;
    final usable = f.accuracy <= r2;
    final threshold = precise ? r1 : r2;
    if (usable && dist <= threshold) {
      _stableCount++;
      _stableSince ??= f.time;
      final span = f.time.difference(_stableSince!).inMilliseconds;
      if (_stableCount >= 3 && span >= 1800) {
        arrived = true;
        arrivedApprox = !precise;
        arrivedAccuracy = f.accuracy;
        feedback.arrived();
      }
    } else {
      _stableCount = 0;
      _stableSince = null;
    }
  }

  void _startCompass() {
    _compassSub?.cancel();
    try {
      final ev = FlutterCompass.events;
      if (ev == null) {
        compassAvailable = false;
        return;
      }
      _compassSub = ev.listen((e) {
        final h = e.heading;
        if (h == null) return;
        heading.value = (h + 360) % 360;
        if (!compassAvailable && mounted) setState(() => compassAvailable = true);
      }, onError: (_) {});
    } catch (_) {
      compassAvailable = false;
    }
  }

  Future<void> _toggle() async {
    if (started) {
      await tracker.stop();
      await _compassSub?.cancel();
      _compassSub = null;
      await WakelockPlus.disable();
      if (mounted) setState(() => started = false);
      return;
    }
    _resetArrival();
    _lastProcessed = null;
    setState(() => started = true);
    await tracker.start();
    if (!mounted) return;
    if (tracker.status != GpsStatus.ok) {
      snack(context, gpsStatusMessage(tracker.status));
      setState(() => started = false);
      return;
    }
    _startCompass();
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  // ----------------------------- اقدامات -----------------------------------

  void _setTarget(TreePoint? t) {
    setState(() {
      target = t;
      _resetArrival();
      _lastProcessed = null;
    });
    p.currentTargetId = t?.seq;
    appState.save(p);
  }

  Future<void> _plant() async {
    final t = target;
    if (t == null) return;
    if (!arrived && !t.planted) {
      final ok = await confirmDialog(
        context,
        'رسیدن هنوز تأیید نشده',
        'برنامه هنوز رسیدن شما به درخت ${fa('${t.seq}')} را تأیید نکرده است. '
            'اگر مطمئن هستید درخت را کاشته‌اید، ثبت شود؟',
        yes: 'ثبت کاشت',
      );
      if (!ok) return;
    }
    t.planted = true;
    t.skipped = false;
    t.plantedAt = DateTime.now().millisecondsSinceEpoch;
    final next = p.nextTarget(t.seq);
    _setTarget(next);
    if (next == null && mounted) {
      snack(context, 'همه درخت‌ها کاشته شدند. آفرین!');
    }
  }

  void _skip() {
    final t = target;
    if (t == null) return;
    t.skipped = true;
    final next = p.nextTarget(t.seq);
    if (next == null || next.seq == t.seq) {
      appState.save(p);
      snack(context, 'نقطه دیگری برای رفتن نمانده است.');
      return;
    }
    _setTarget(next);
  }

  void _previous() {
    final t = target;
    final prev = p.previousTarget(t?.seq ?? 1 << 30);
    if (prev == null) {
      snack(context, 'درخت قبلی وجود ندارد.');
      return;
    }
    _setTarget(prev);
  }

  Future<void> _settings() async {
    final r = TextEditingController(text: fmtNum(p.settings.arrivalRadius));
    final f = TextEditingController(text: fmtNum(p.settings.fallbackRadius));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تنظیمات رسیدن'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: r,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'شعاع رسیدن دقیق (متر)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: f,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'شعاع رسیدن تقریبی (متر)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text(
                'اگر خطای GPS از شعاع دقیق بیشتر باشد، رسیدن فقط با شعاع تقریبی و با برچسب «تقریبی» تأیید می‌شود. '
                'اگر خطای GPS از شعاع تقریبی هم بیشتر باشد، رسیدن اصلاً تأیید نمی‌شود.',
                style: TextStyle(fontSize: 12.5, color: Colors.black54)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      ),
    );
    if (ok == true) {
      final rv = parseNum(r.text);
      final fv = parseNum(f.text);
      if (rv != null && rv >= 1 && rv <= 50) p.settings.arrivalRadius = rv;
      if (fv != null && fv >= p.settings.arrivalRadius && fv <= 100) {
        p.settings.fallbackRadius = fv;
      }
      await appState.save(p);
      if (mounted) setState(_resetArrival);
    }
    r.dispose();
    f.dispose();
  }

  void _help() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('پایدار ماندن GPS'),
        content: const SingleChildScrollView(
          child: Text(
            '• هنگام راهنمایی، صفحه روشن می‌ماند و برنامه باید باز و در جلو باشد.\n\n'
            '• در تنظیمات اندروید: برنامه‌ها ← باغ‌نشان ← باتری، گزینه «بدون محدودیت» (Unrestricted) را انتخاب کنید.\n\n'
            '• حالت «صرفه‌جویی باتری» را خاموش کنید؛ ممکن است GPS را قطع کند.\n\n'
            '• موقعیت مکانی را روی «دقیق» (Precise) بگذارید.\n\n'
            '• در برخی گوشی‌ها (شیائومی، سامسونگ، هوآوی) گزینه جداگانه «بهینه‌سازی باتری» یا «اجرای خودکار» هم وجود دارد.\n\n'
            '• برای قطب‌نما، گوشی را دور از آهنربا و فلز نگه دارید و در صورت نیاز با حرکت ∞ در هوا کالیبره کنید.',
            style: TextStyle(height: 1.6),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('متوجه شدم')),
        ],
      ),
    );
  }

  // ----------------------------- رابط -------------------------------------

  Widget _banner({
    required Color color,
    required IconData icon,
    required String title,
    String? subtitle,
    double titleSize = 17,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: titleSize, fontWeight: FontWeight.w700, color: color)),
                if (subtitle != null)
                  Text(subtitle, style: const TextStyle(fontSize: 13, color: Colors.black87)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBanner(GpsFix? f, double? dist) {
    final s = p.settings;
    final r1 = s.arrivalRadius;
    final r2 = math.max(s.fallbackRadius, r1);
    if (!started) {
      return _banner(
          color: kNeutral,
          icon: Icons.play_circle_outline,
          title: 'برای شروع، «شروع راهنمایی» را بزنید.');
    }
    if (tracker.status != GpsStatus.ok && tracker.status != GpsStatus.unknown) {
      return _banner(
          color: kRed,
          icon: Icons.location_off,
          title: gpsStatusMessage(tracker.status));
    }
    if (arrived) {
      return _banner(
        color: kGreen,
        icon: Icons.check_circle,
        title: 'به محل کاشت درخت رسیدی',
        titleSize: 20,
        subtitle: arrivedApprox
            ? 'رسیدن تقریبی تأیید شد (خطای GPS حدود ±${fa(arrivedAccuracy.toStringAsFixed(1))} متر)'
            : 'رسیدن تأیید شد (خطای GPS ±${fa(arrivedAccuracy.toStringAsFixed(1))} متر)',
      );
    }
    if (f == null) {
      return _banner(
          color: kOrange,
          icon: Icons.satellite_alt,
          title: 'در حال دریافت GPS…',
          subtitle: 'در فضای باز بایستید و چند ثانیه صبر کنید.');
    }
    if (tracker.stale) {
      return _banner(
          color: kRed,
          icon: Icons.signal_cellular_connected_no_internet_0_bar,
          title: 'موقعیت جدید نمی‌رسد',
          subtitle: 'ممکن است حالت صرفه‌جویی باتری GPS را قطع کرده باشد. در حال تلاش دوباره…');
    }
    if (f.accuracy > r2) {
      return _banner(
          color: kOrange,
          icon: Icons.gps_not_fixed,
          title: 'دقت GPS کافی نیست (±${fa(f.accuracy.toStringAsFixed(0))} متر)',
          subtitle: 'تا خطا از ${fa(fmtNum(r2))} متر کمتر نشود، رسیدن تأیید نمی‌شود.');
    }
    if (dist != null && dist <= (f.accuracy <= r1 ? r1 : r2) * 2.5) {
      return _banner(
          color: kBlue,
          icon: Icons.near_me,
          title: 'نزدیک هدف هستید',
          subtitle: 'هنوز رسیدن تأیید نشده؛ همان‌جا کمی بایستید.');
    }
    return _banner(
        color: kBlue,
        icon: Icons.directions_walk,
        title: 'در حال حرکت به سمت درخت',
        subtitle: 'دقت GPS: ±${fa(f.accuracy.toStringAsFixed(1))} متر');
  }

  Widget _arrow(double? bearing) {
    if (arrived) {
      return const Icon(Icons.check_circle, size: 96, color: kGreen);
    }
    if (bearing == null) {
      return const Icon(Icons.navigation_outlined, size: 96, color: kNeutral);
    }
    return ValueListenableBuilder<double?>(
      valueListenable: heading,
      builder: (context, h, _) {
        final useCompass = compassAvailable && h != null;
        final angle = ((useCompass ? bearing - h : bearing) * math.pi) / 180.0;
        return Transform.rotate(
          angle: angle,
          child: const Icon(Icons.navigation, size: 96, color: kBlue),
        );
      },
    );
  }

  String _directionText(double? bearing) {
    if (bearing == null) return '';
    final h = heading.value;
    if (compassAvailable && h != null) {
      var d = (bearing - h + 540) % 360 - 180;
      final base = '${cardinalFa(bearing)} (${fa(bearing.toStringAsFixed(0))}°)';
      if (d.abs() < 20) return 'مستقیم جلو • $base';
      return d > 0 ? 'به راست بچرخید • $base' : 'به چپ بچرخید • $base';
    }
    return 'جهت: ${cardinalFa(bearing)} (${fa(bearing.toStringAsFixed(0))}°) ';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final t = target;
    if (t == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('راهنمای کاشت')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.celebration, size: 80, color: kGreen),
                const SizedBox(height: 12),
                Text(
                    p.totalPoints == 0
                        ? 'نقطه فعالی برای کاشت وجود ندارد.'
                        : 'همه درخت‌ها کاشته شدند. آفرین!',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center),
                const SizedBox(height: 20),
                BigButton(
                    label: 'بازگشت به نقشه',
                    icon: Icons.map,
                    onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
        ),
      );
    }
    final f = tracker.last;
    final showFix = started ? f : null;
    double? dist, bearing;
    if (showFix != null) {
      dist = haversine(showFix.lat, showFix.lng, t.lat, t.lng);
      bearing = bearingDeg(showFix.lat, showFix.lng, t.lat, t.lng);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('راهنمای کاشت'),
        actions: [
          IconButton(
              tooltip: 'تنظیمات رسیدن',
              onPressed: _settings,
              icon: const Icon(Icons.tune)),
          IconButton(
              tooltip: 'راهنمای پایداری GPS',
              onPressed: _help,
              icon: const Icon(Icons.help_outline)),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              _statusBanner(showFix, dist),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(width: 104, height: 104, child: Center(child: _arrow(bearing))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('درخت شماره ${fa('${t.seq}')}  •  ردیف ${fa('${t.row}')}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        Text(
                          dist == null ? '— متر' : formatMeters(dist),
                          style: const TextStyle(
                              fontSize: 34, fontWeight: FontWeight.w700, color: kBlue),
                        ),
                        Text(
                          bearing == null
                              ? (t.planted ? 'این درخت قبلاً کاشته شده است.' : '')
                              : _directionText(bearing),
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        if (started && bearing != null && !compassAvailable)
                          const Text(
                              'قطب‌نما در دسترس نیست؛ فلش نسبت به شمال است (بالا = شمال).',
                              style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: p.totalPoints == 0 ? 0 : p.plantedCount / p.totalPoints,
                      minHeight: 8,
                      color: kGreen,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${fa('${p.plantedCount}')} از ${fa('${p.totalPoints}')}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: OrchardMap(
                    project: p,
                    user: showFix,
                    targetId: t.seq,
                    onTreeTap: (tree) => showTreeSheet(context, p, tree,
                        onNavigate: (x) => _setTarget(x)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (arrived)
                BigButton(
                  label: 'ثبت کاشت و رفتن به درخت بعدی',
                  icon: Icons.check_circle,
                  height: 68,
                  onPressed: _plant,
                )
              else ...[
                BigButton(
                  label: started ? 'توقف راهنمایی' : 'شروع راهنمایی',
                  icon: started ? Icons.stop_circle : Icons.play_circle,
                  color: started ? kRed : kBlue,
                  height: 60,
                  onPressed: _toggle,
                ),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: BigButton(
                      label: 'ثبت کاشت',
                      icon: Icons.check,
                      outlined: true,
                      height: 50,
                      onPressed: _plant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: BigButton(
                      label: 'رد کردن نقطه',
                      icon: Icons.skip_next,
                      outlined: true,
                      color: kOrange,
                      height: 50,
                      onPressed: _skip,
                    ),
                  ),
                ]),
              ],
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: BigButton(
                    label: 'درخت قبلی',
                    icon: Icons.skip_previous,
                    outlined: true,
                    color: kDarkGreen,
                    height: 50,
                    onPressed: _previous,
                  ),
                ),
                const SizedBox(width: 6),
                if (arrived) ...[
                  Expanded(
                    child: BigButton(
                      label: 'رد کردن نقطه',
                      icon: Icons.skip_next,
                      outlined: true,
                      color: kOrange,
                      height: 50,
                      onPressed: _skip,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: BigButton(
                    label: 'بازگشت به نقشه',
                    icon: Icons.map,
                    outlined: true,
                    color: kDarkGreen,
                    height: 50,
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
