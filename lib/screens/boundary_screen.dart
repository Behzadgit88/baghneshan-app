import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/geo.dart';
import '../core/gps.dart';
import '../core/models.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';

/// ثبت گوشه‌های زمین با GPS واقعی گوشی.
class BoundaryScreen extends StatefulWidget {
  final Project project;
  const BoundaryScreen({super.key, required this.project});

  @override
  State<BoundaryScreen> createState() => _BoundaryScreenState();
}

class _BoundaryScreenState extends State<BoundaryScreen> {
  final GpsTracker tracker = GpsTracker();
  late List<Corner> corners;
  bool finished = false;
  int? retakeIndex;

  Project get p => widget.project;

  @override
  void initState() {
    super.initState();
    corners = p.corners
        .map((c) => Corner(lat: c.lat, lng: c.lng, accuracy: c.accuracy, time: c.time))
        .toList();
    finished = p.boundaryDone && corners.length >= 3;
    tracker.start();
  }

  @override
  void dispose() {
    tracker.dispose();
    super.dispose();
  }

  bool get _changedFromSaved {
    if (corners.length != p.corners.length) return true;
    for (var i = 0; i < corners.length; i++) {
      if (corners[i].lat != p.corners[i].lat || corners[i].lng != p.corners[i].lng) {
        return true;
      }
    }
    return false;
  }

  /// فقط هشدار خروج وقتی مرز قبلاً ذخیره شده بوده و تغییر کرده است.
  bool get _dirty => p.boundaryDone && _changedFromSaved;

  /// پیش‌نویس تا زمان ذخیره نهایی روی گوشی نگه داشته می‌شود
  /// (اگر اندروید برنامه را ببندد، گوشه‌های ثبت‌شده از بین نمی‌روند).
  void _persistDraft() {
    if (p.boundaryDone) return;
    p.corners = corners
        .map((c) => Corner(lat: c.lat, lng: c.lng, accuracy: c.accuracy, time: c.time))
        .toList();
    appState.save(p);
  }

  BoundaryReport _report() => validateBoundary(
        corners.map((c) => LatLng(c.lat, c.lng)).toList(),
        accuracies: corners.map((c) => c.accuracy).toList(),
      );

  (String, Color) _quality(double a) {
    if (a <= 5) return ('عالی', kGreen);
    if (a <= 10) return ('خوب', kGreen);
    if (a <= 20) return ('ضعیف', kOrange);
    return ('بسیار ضعیف', kRed);
  }

  Future<void> _capture() async {
    if (tracker.status != GpsStatus.ok) {
      snack(context, gpsStatusMessage(tracker.status));
      await tracker.start();
      return;
    }
    final fix = tracker.averagedRecent();
    final last = tracker.last;
    if (fix == null || last == null) {
      snack(context, 'هنوز موقعیت GPS دریافت نشده. چند ثانیه صبر کنید و بیرون از ساختمان بایستید.');
      return;
    }
    if (DateTime.now().difference(last.time).inSeconds > 10) {
      snack(context, 'دریافت GPS قطع شده است؛ منتظر موقعیت جدید بمانید.');
      return;
    }
    if (fix.accuracy > 25) {
      final ok = await confirmDialog(
        context,
        'دقت GPS ضعیف است',
        'خطای فعلی حدود ${fa(fix.accuracy.toStringAsFixed(0))} متر است. '
            'بهتر است کمی صبر کنید یا به جای بازتر بروید. با این دقت ثبت شود؟',
        yes: 'ثبت با همین دقت',
        no: 'صبر می‌کنم',
      );
      if (!ok) return;
    }
    final c = Corner(
      lat: fix.lat,
      lng: fix.lng,
      accuracy: fix.accuracy,
      time: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() {
      if (retakeIndex != null && retakeIndex! < corners.length) {
        corners[retakeIndex!] = c;
        retakeIndex = null;
      } else {
        corners.add(c);
      }
    });
    _persistDraft();
    if (mounted && fix.accuracy > 12) {
      snack(context,
          'ثبت شد، اما دقت ضعیف بود (±${fa(fix.accuracy.toStringAsFixed(0))} متر). در صورت امکان دوباره ثبت کنید.');
    }
  }

  Future<void> _save() async {
    final rep = _report();
    if (rep.hasErrors || corners.length < 3) return;
    final hadTrees = p.trees.isNotEmpty;
    final changed = _changedFromSaved;
    if (hadTrees && changed) {
      final ok = await confirmDialog(
        context,
        'تغییر مرز',
        'با تغییر مرز، نقاط کاشت و وضعیت کاشت این پروژه پاک می‌شود و باید دوباره طراحی کنید. ادامه می‌دهید؟',
        yes: 'ادامه و پاک‌کردن نقاط',
      );
      if (!ok) return;
    }
    p.corners = corners
        .map((c) => Corner(lat: c.lat, lng: c.lng, accuracy: c.accuracy, time: c.time))
        .toList();
    p.boundaryDone = true;
    if (changed || hadTrees && !p.layoutAccepted) {
      p.trees = [];
      p.layoutAccepted = false;
      p.currentTargetId = null;
    }
    await appState.save(p);
    if (mounted) {
      snack(context, 'مرز زمین ذخیره شد. حالا «طراحی محل کاشت» را بزنید.');
      Navigator.pop(context);
    }
  }

  Widget _gpsCard() {
    return ListenableBuilder(
      listenable: tracker,
      builder: (context, _) {
        final f = tracker.last;
        if (tracker.status != GpsStatus.ok && tracker.status != GpsStatus.unknown) {
          return Card(
            color: kRed.withAlpha(25),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.location_off, color: kRed),
                    const SizedBox(width: 8),
                    Expanded(child: Text(gpsStatusMessage(tracker.status))),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    if (tracker.status == GpsStatus.serviceDisabled)
                      OutlinedButton(
                          onPressed: tracker.openLocationSettings,
                          child: const Text('روشن کردن GPS')),
                    if (tracker.status == GpsStatus.deniedForever)
                      OutlinedButton(
                          onPressed: tracker.openAppSettings,
                          child: const Text('تنظیمات برنامه')),
                    FilledButton(
                        onPressed: () => tracker.start(), child: const Text('تلاش دوباره')),
                  ]),
                ],
              ),
            ),
          );
        }
        if (f == null) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Row(children: [
                SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3)),
                SizedBox(width: 12),
                Expanded(child: Text('در حال دریافت موقعیت GPS… بیرون از ساختمان و در فضای باز بایستید.')),
              ]),
            ),
          );
        }
        final (label, color) = _quality(f.accuracy);
        return Card(
          color: color.withAlpha(25),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.gps_fixed, color: color),
                  const SizedBox(width: 8),
                  Text('دقت GPS: ±${fa(f.accuracy.toStringAsFixed(1))} متر ($label)',
                      style: TextStyle(fontWeight: FontWeight.w700, color: color)),
                ]),
                const SizedBox(height: 6),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    'Lat ${f.lat.toStringAsFixed(7)}   Lng ${f.lng.toStringAsFixed(7)}',
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
                if (tracker.stale)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('⚠ موقعیت جدید نمی‌رسد؛ ممکن است حالت صرفه‌جویی باتری فعال باشد.',
                        style: TextStyle(color: kRed)),
                  ),
                if (f.accuracy > 12)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                        'دقت ضعیف است. کمی صبر کنید یا به فضای بازتر بروید؛ در غیر این صورت گوشه را بعداً دوباره ثبت کنید.',
                        style: TextStyle(color: kOrange)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _cornerList() {
    if (corners.isEmpty) return const SizedBox.shrink();
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorder: (o, n) {
        setState(() {
          if (n > o) n -= 1;
          final c = corners.removeAt(o);
          corners.insert(n, c);
          retakeIndex = null;
        });
        _persistDraft();
      },
      children: [
        for (var i = 0; i < corners.length; i++)
          Card(
            key: ObjectKey(corners[i]),
            color: retakeIndex == i ? kOrange.withAlpha(40) : null,
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: kDarkGreen,
                foregroundColor: Colors.white,
                child: Text(fa('${i + 1}')),
              ),
              title: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                    '${corners[i].lat.toStringAsFixed(6)}, ${corners[i].lng.toStringAsFixed(6)}',
                    style: const TextStyle(fontSize: 14)),
              ),
              subtitle: Text('دقت ±${fa(corners[i].accuracy.toStringAsFixed(0))} متر',
                  style: TextStyle(
                      color: corners[i].accuracy > 15 ? kOrange : Colors.black54)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'ثبت دوباره این گوشه',
                    icon: const Icon(Icons.my_location, color: kBlue),
                    onPressed: () => setState(() => retakeIndex = i),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(Icons.delete_outline, color: kRed),
                    onPressed: () {
                      setState(() {
                        corners.removeAt(i);
                        retakeIndex = null;
                        if (corners.length < 3) finished = false;
                      });
                      _persistDraft();
                    },
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _reportCard(BoundaryReport rep) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('مساحت تقریبی: ${formatArea(rep.area)}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text('محیط تقریبی: ${formatMeters(rep.perimeter)}',
                style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 4),
            const Text('این اعداد با دقت GPS گوشی محاسبه شده‌اند و فقط تقریبی‌اند.',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
            for (final i in rep.issues)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                        i.level == IssueLevel.error ? Icons.error : Icons.warning_amber,
                        color: i.level == IssueLevel.error ? kRed : kOrange,
                        size: 20),
                    const SizedBox(width: 6),
                    Expanded(child: Text(i.message)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCapture = !finished || retakeIndex != null;
    final rep = corners.length >= 3 ? _report() : null;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await confirmDialog(context, 'خروج بدون ذخیره؟',
            'تغییرات مرز ذخیره نشده است.',
            yes: 'خروج', no: 'ماندن');
        if (ok && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('ثبت مرز زمین')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _gpsCard(),
              const SizedBox(height: 8),
              SizedBox(
                height: 250,
                child: ListenableBuilder(
                  listenable: tracker,
                  builder: (context, _) =>
                      BoundaryMap(corners: corners, closed: finished, user: tracker.last),
                ),
              ),
              const SizedBox(height: 10),
              if (corners.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'به یکی از گوشه‌های زمین بروید و دکمه ثبت را بزنید. سپس به گوشه بعدی بروید. '
                    'گوشه‌ها را پشت‌سرهم و دور زمین ثبت کنید (حداقل ۳ گوشه).',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              if (canCapture)
                BigButton(
                  label: retakeIndex != null
                      ? 'ثبت دوباره گوشه ${fa('${retakeIndex! + 1}')}'
                      : 'ثبت گوشه زمین',
                  icon: Icons.add_location_alt,
                  height: 76,
                  color: retakeIndex != null ? kOrange : kGreen,
                  onPressed: _capture,
                ),
              if (retakeIndex != null)
                TextButton(
                    onPressed: () => setState(() => retakeIndex = null),
                    child: const Text('انصراف از ثبت دوباره')),
              const SizedBox(height: 10),
              Text('تعداد گوشه‌های ثبت‌شده: ${fa('${corners.length}')}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              _cornerList(),
              if (!finished) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: BigButton(
                      label: 'حذف آخرین',
                      icon: Icons.undo,
                      outlined: true,
                      color: kRed,
                      height: 56,
                      onPressed: corners.isEmpty
                          ? null
                          : () {
                              setState(() {
                                corners.removeLast();
                                retakeIndex = null;
                              });
                              _persistDraft();
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BigButton(
                      label: 'پایان ثبت مرز',
                      icon: Icons.flag,
                      color: kDarkGreen,
                      height: 56,
                      onPressed: corners.length < 3
                          ? null
                          : () => setState(() {
                                finished = true;
                                retakeIndex = null;
                              }),
                    ),
                  ),
                ]),
                if (corners.length < 3)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('برای پایان، حداقل سه گوشه لازم است.',
                        style: TextStyle(color: Colors.black54)),
                  ),
              ],
              if (finished && rep != null) ...[
                const SizedBox(height: 8),
                _reportCard(rep),
                const SizedBox(height: 8),
                BigButton(
                  label: 'ذخیره مرز',
                  icon: Icons.save,
                  onPressed: rep.hasErrors ? null : _save,
                ),
                const SizedBox(height: 8),
                BigButton(
                  label: 'ادامه ثبت گوشه‌ها',
                  icon: Icons.edit_location,
                  outlined: true,
                  height: 56,
                  onPressed: () => setState(() => finished = false),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
