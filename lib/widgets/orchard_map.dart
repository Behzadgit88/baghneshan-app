import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geo.dart';
import '../core/gps.dart';
import '../core/models.dart';
import '../core/util.dart';

const Color kGreen = Color(0xFF2E9E4F);
const Color kDarkGreen = Color(0xFF1B5E20);
const Color kBlue = Color(0xFF1565C0);
const Color kNeutral = Color(0xFF8B8F86);
const Color kTrunk = Color(0xFF6D4C41);
const Color kOrange = Color(0xFFF57C00);
const Color kRed = Color(0xFFC62828);

void _drawText(Canvas canvas, String s, Offset anchor,
    {double size = 12,
    Color color = Colors.black87,
    bool bold = false,
    bool centered = true,
    Color? background}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontSize: size,
        color: color,
        fontFamily: 'Vazirmatn',
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        background: background == null ? null : (Paint()..color = background),
      ),
    ),
    textDirection: TextDirection.rtl,
  )..layout();
  final pos = centered ? anchor - Offset(tp.width / 2, 0) : anchor;
  tp.paint(canvas, pos);
}

void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint,
    {double dash = 8, double gap = 6}) {
  final total = (b - a).distance;
  if (total < 1) return;
  final dir = (b - a) / total;
  var d = 0.0;
  while (d < total) {
    final e = math.min(d + dash, total);
    canvas.drawLine(a + dir * d, a + dir * e, paint);
    d += dash + gap;
  }
}

// ---------------------------------------------------------------------------
// نقشه تعاملی باغ
// ---------------------------------------------------------------------------

class _MapData {
  final List<Offset> boundary;
  final List<Offset> treePos;
  final List<List<Offset>> rowLines;
  final Map<int, Offset> rowStart;
  final Rect bounds;
  final double minSpacing;
  _MapData(this.boundary, this.treePos, this.rowLines, this.rowStart,
      this.bounds, this.minSpacing);
}

class OrchardMap extends StatefulWidget {
  final Project project;
  final GpsFix? user;
  final int? targetId;
  final void Function(TreePoint tree)? onTreeTap;

  const OrchardMap({
    super.key,
    required this.project,
    this.user,
    this.targetId,
    this.onTreeTap,
  });

  @override
  State<OrchardMap> createState() => _OrchardMapState();
}

class _OrchardMapState extends State<OrchardMap> {
  double _scale = 1;
  Offset _off = Offset.zero;
  Size _size = Size.zero;
  bool _fitted = false;
  String _viewKey = '';
  String _dataKey = '';
  _MapData? _data;
  bool _legend = true;

  double _s0 = 1;
  Offset _o0 = Offset.zero;
  Offset _wf = Offset.zero;

  String _computeViewKey(Project p) {
    var s = 0.0;
    for (final c in p.corners) {
      s += c.lat + c.lng;
    }
    return '${p.id}|${p.corners.length}|$s';
  }

  String _computeDataKey(Project p) {
    final t = p.trees;
    var off = 0;
    for (final x in t) {
      if (x.disabled) off++;
    }
    return '${_computeViewKey(p)}|$off|${t.length}|${t.isEmpty ? 0 : t.first.lat}|${t.isEmpty ? 0 : t.last.lat}|${p.settings.treeSpacing}|${p.settings.rowSpacing}';
  }

  void _ensureData() {
    final p = widget.project;
    final dk = _computeDataKey(p);
    final vk = _computeViewKey(p);
    if (dk == _dataKey && _data != null) return;
    _dataKey = dk;
    if (vk != _viewKey) {
      _viewKey = vk;
      _fitted = false;
    }
    final proj = p.projection;
    final boundary = p.corners
        .map((c) {
          final l = proj.toLocal(c.lat, c.lng);
          return Offset(l.x, l.y);
        })
        .toList();
    final pos = <Offset>[];
    final rowFirst = <int, int>{};
    final rowLast = <int, int>{};
    for (var i = 0; i < p.trees.length; i++) {
      final t = p.trees[i];
      final l = proj.toLocal(t.lat, t.lng);
      pos.add(Offset(l.x, l.y));
      if (t.disabled) continue;
      final f = rowFirst[t.row];
      if (f == null || t.indexInRow < p.trees[f].indexInRow) rowFirst[t.row] = i;
      final la = rowLast[t.row];
      if (la == null || t.indexInRow > p.trees[la].indexInRow) rowLast[t.row] = i;
    }
    final lines = <List<Offset>>[];
    final starts = <int, Offset>{};
    rowFirst.forEach((row, fi) {
      final li = rowLast[row]!;
      lines.add([pos[fi], pos[li]]);
      starts[row] = pos[fi];
    });
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    void ext(Offset o) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }

    for (final b in boundary) {
      ext(b);
    }
    if (boundary.isEmpty) {
      for (final o in pos) {
        ext(o);
      }
    }
    final bounds = minX.isFinite
        ? Rect.fromLTRB(minX, minY, maxX, maxY)
        : const Rect.fromLTRB(-10, -10, 10, 10);
    _data = _MapData(
      boundary,
      pos,
      lines,
      starts,
      bounds,
      math.min(p.settings.treeSpacing, p.settings.rowSpacing),
    );
  }

  void _fit() {
    final d = _data;
    if (d == null || _size.isEmpty) return;
    final b = d.bounds;
    final w = math.max(b.width, 5.0);
    final h = math.max(b.height, 5.0);
    const pad = 32.0;
    final sx = (_size.width - pad * 2) / w;
    final sy = (_size.height - pad * 2) / h;
    _scale = math.max(0.02, math.min(sx, sy));
    _off = Offset(_size.width / 2 - b.center.dx * _scale,
        _size.height / 2 + b.center.dy * _scale);
  }

  Offset _w2s(Offset w) => Offset(_off.dx + w.dx * _scale, _off.dy - w.dy * _scale);

  void _zoomBy(double f) {
    final cx = _size.width / 2, cy = _size.height / 2;
    final wf = Offset((cx - _off.dx) / _scale, (_off.dy - cy) / _scale);
    final ns = (_scale * f).clamp(0.02, 400.0).toDouble();
    setState(() {
      _scale = ns;
      _off = Offset(cx - wf.dx * ns, cy + wf.dy * ns);
    });
  }

  void _centerOnUser() {
    final u = widget.user;
    if (u == null) return;
    final proj = widget.project.projection;
    final l = proj.toLocal(u.lat, u.lng);
    setState(() {
      _off = Offset(_size.width / 2 - l.x * _scale, _size.height / 2 + l.y * _scale);
    });
  }

  void _tap(Offset p) {
    final cb = widget.onTreeTap;
    final d = _data;
    if (cb == null || d == null) return;
    final trees = widget.project.trees;
    TreePoint? best;
    var bd = double.infinity;
    for (var i = 0; i < trees.length; i++) {
      final dist = (_w2s(d.treePos[i]) - p).distance;
      if (dist < bd) {
        bd = dist;
        best = trees[i];
      }
    }
    final lim = math.max(22.0, _MapPainter.iconSizeFor(_scale, d.minSpacing) * 0.9);
    if (best != null && bd <= lim) cb(best);
  }

  @override
  Widget build(BuildContext context) {
    _ensureData();
    return LayoutBuilder(builder: (context, cons) {
      _size = Size(cons.maxWidth, cons.maxHeight);
      if (!_fitted) {
        _fit();
        _fitted = true;
      }
      final d = _data!;
      Offset? userLocal;
      if (widget.user != null) {
        final l = widget.project.projection
            .toLocal(widget.user!.lat, widget.user!.lng);
        userLocal = Offset(l.x, l.y);
      }
      return ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (det) {
                  _s0 = _scale;
                  _o0 = _off;
                  final f = det.localFocalPoint;
                  _wf = Offset((f.dx - _o0.dx) / _s0, (_o0.dy - f.dy) / _s0);
                },
                onScaleUpdate: (det) {
                  final ns = (_s0 * det.scale).clamp(0.02, 400.0).toDouble();
                  setState(() {
                    _scale = ns;
                    _off = Offset(det.localFocalPoint.dx - _wf.dx * ns,
                        det.localFocalPoint.dy + _wf.dy * ns);
                  });
                },
                onTapUp: (det) => _tap(det.localPosition),
                child: CustomPaint(
                  painter: _MapPainter(
                    data: d,
                    project: widget.project,
                    scale: _scale,
                    off: _off,
                    targetId: widget.targetId,
                    user: userLocal,
                    userAcc: widget.user?.accuracy ?? 0,
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
            Positioned(
              left: 8,
              bottom: 8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MapBtn(icon: Icons.add, tip: 'بزرگ‌نمایی', onTap: () => _zoomBy(1.5)),
                  const SizedBox(height: 6),
                  _MapBtn(icon: Icons.remove, tip: 'کوچک‌نمایی', onTap: () => _zoomBy(1 / 1.5)),
                  const SizedBox(height: 6),
                  _MapBtn(
                      icon: Icons.fit_screen,
                      tip: 'نمایش کل زمین',
                      onTap: () => setState(_fit)),
                  if (widget.user != null) ...[
                    const SizedBox(height: 6),
                    _MapBtn(
                        icon: Icons.my_location,
                        tip: 'موقعیت من',
                        onTap: _centerOnUser),
                  ],
                ],
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: _legend
                  ? _Legend(onClose: () => setState(() => _legend = false))
                  : _MapBtn(
                      icon: Icons.info_outline,
                      tip: 'راهنمای رنگ‌ها',
                      onTap: () => setState(() => _legend = true)),
            ),
          ],
        ),
      );
    });
  }
}

class _MapBtn extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const _MapBtn({required this.icon, required this.tip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tip,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: kDarkGreen),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final VoidCallback onClose;
  const _Legend({required this.onClose});

  Widget _row(IconData i, Color c, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 18, color: c),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withAlpha(235),
      elevation: 3,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onClose,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _row(Icons.check_circle, kGreen, 'کاشته‌شده'),
              _row(Icons.park, kBlue, 'مقصد بعدی'),
              _row(Icons.park_outlined, kNeutral, 'کاشته‌نشده'),
              _row(Icons.block, kRed, 'غیرفعال'),
              _row(Icons.my_location, kOrange, 'موقعیت شما'),
              const Text('(برای بستن لمس کنید)',
                  style: TextStyle(fontSize: 10, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  final _MapData data;
  final Project project;
  final double scale;
  final Offset off;
  final int? targetId;
  final Offset? user;
  final double userAcc;

  _MapPainter({
    required this.data,
    required this.project,
    required this.scale,
    required this.off,
    required this.targetId,
    required this.user,
    required this.userAcc,
  });

  static double iconSizeFor(double scale, double minSpacing) =>
      (scale * minSpacing * 0.8).clamp(5.0, 30.0).toDouble();

  Offset w2s(Offset w) => Offset(off.dx + w.dx * scale, off.dy - w.dy * scale);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF4F7F1));

    // مرز زمین
    if (data.boundary.length >= 3) {
      final path = Path();
      for (var i = 0; i < data.boundary.length; i++) {
        final s = w2s(data.boundary[i]);
        if (i == 0) {
          path.moveTo(s.dx, s.dy);
        } else {
          path.lineTo(s.dx, s.dy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = const Color(0xFFDDEFD8));
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round
            ..color = kDarkGreen);
    }

    // خطوط ردیف
    final rowPaint = Paint()
      ..color = kNeutral.withAlpha(90)
      ..strokeWidth = 1;
    for (final l in data.rowLines) {
      canvas.drawLine(w2s(l[0]), w2s(l[1]), rowPaint);
    }

    // درخت‌ها
    final icon = iconSizeFor(scale, data.minSpacing);
    final showLabels = scale * data.minSpacing >= 38;
    final view = Rect.fromLTWH(-30, -30, size.width + 60, size.height + 60);
    final trees = project.trees;
    Offset? targetScreen;
    for (var i = 0; i < trees.length; i++) {
      final t = trees[i];
      final s = w2s(data.treePos[i]);
      final isTarget = t.seq == targetId;
      if (isTarget) targetScreen = s;
      if (!view.contains(s)) continue;
      _drawTree(canvas, s, icon, t, isTarget);
      if (showLabels && !t.disabled) {
        _drawText(canvas, fa('${t.seq}'), s + Offset(0, icon * 0.75 + 1),
            size: 11, color: Colors.black87, bold: isTarget);
      }
    }
    if (scale * project.settings.rowSpacing >= 18) {
      data.rowStart.forEach((row, p) {
        final s = w2s(p);
        if (!view.contains(s)) return;
        _drawText(canvas, 'ردیف ${fa('$row')}', s + Offset(-icon - 6, -8),
            size: 11,
            color: kDarkGreen,
            bold: true,
            centered: false,
            background: Colors.white.withAlpha(180));
      });
    }

    // موقعیت کاربر و خط تا مقصد
    if (user != null) {
      final u = w2s(user!);
      if (targetScreen != null) {
        _dashedLine(
            canvas,
            u,
            targetScreen,
            Paint()
              ..color = kBlue.withAlpha(200)
              ..strokeWidth = 2);
      }
      final accPx = math.min(userAcc * scale, 400.0);
      if (accPx > 4) {
        canvas.drawCircle(u, accPx, Paint()..color = kOrange.withAlpha(35));
        canvas.drawCircle(
            u,
            accPx,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = kOrange.withAlpha(120)
              ..strokeWidth = 1);
      }
      canvas.drawCircle(u, 9, Paint()..color = Colors.white);
      canvas.drawCircle(u, 6.5, Paint()..color = kOrange);
    }
  }

  void _drawTree(Canvas canvas, Offset c, double s, TreePoint t, bool isTarget) {
    if (t.disabled) {
      final p = Paint()
        ..color = kRed.withAlpha(150)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      final r = math.max(3.0, s * 0.35);
      canvas.drawLine(c + Offset(-r, -r), c + Offset(r, r), p);
      canvas.drawLine(c + Offset(-r, r), c + Offset(r, -r), p);
      return;
    }
    final fill = isTarget ? kBlue : (t.planted ? kGreen : kNeutral);
    if (s < 10) {
      final r = isTarget ? 6.0 : s * 0.5;
      if (t.planted || isTarget) {
        canvas.drawCircle(c, r, Paint()..color = fill);
      } else {
        canvas.drawCircle(
            c,
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = fill);
      }
      if (isTarget) {
        canvas.drawCircle(
            c,
            r + 4,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = kBlue);
      }
      return;
    }
    final r = s * 0.5 * (isTarget ? 1.3 : 1.0);
    // تنه
    canvas.drawRect(
        Rect.fromCenter(center: c + Offset(0, r * 0.95), width: r * 0.3, height: r * 0.8),
        Paint()..color = kTrunk);
    // تاج
    final canopy = Paint()..color = t.planted || isTarget ? fill : fill.withAlpha(230);
    canvas.drawCircle(c + Offset(0, -r * 0.1), r, canopy);
    if (!t.planted && !isTarget) {
      canvas.drawCircle(
          c + Offset(0, -r * 0.1),
          r * 0.55,
          Paint()..color = const Color(0xFFD9DDD3));
    }
    if (isTarget) {
      canvas.drawCircle(
          c,
          r * 1.55,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = kBlue);
    }
    if (t.planted) {
      // علامت تیک تا فقط به رنگ وابسته نباشد
      final k = r * 0.5;
      final cc = c + Offset(0, -r * 0.1);
      final path = Path()
        ..moveTo(cc.dx - k * 0.7, cc.dy)
        ..lineTo(cc.dx - k * 0.15, cc.dy + k * 0.55)
        ..lineTo(cc.dx + k * 0.8, cc.dy - k * 0.55);
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.5, r * 0.18)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white);
    } else if (t.skipped) {
      canvas.drawCircle(
          c + Offset(0, -r * 0.1),
          r + 2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = kOrange);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => true;
}

// ---------------------------------------------------------------------------
// نقشه ساده مرز برای صفحه ثبت گوشه‌ها
// ---------------------------------------------------------------------------

class BoundaryMap extends StatelessWidget {
  final List<Corner> corners;
  final bool closed;
  final GpsFix? user;
  const BoundaryMap({super.key, required this.corners, required this.closed, this.user});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CustomPaint(
        painter: _BoundaryPainter(corners, closed, user),
        size: Size.infinite,
      ),
    );
  }
}

class _BoundaryPainter extends CustomPainter {
  final List<Corner> corners;
  final bool closed;
  final GpsFix? user;
  _BoundaryPainter(this.corners, this.closed, this.user);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF4F7F1));
    final latlngs = <LatLng>[
      ...corners.map((c) => LatLng(c.lat, c.lng)),
      if (user != null) LatLng(user!.lat, user!.lng),
    ];
    if (latlngs.isEmpty) {
      _drawText(canvas, 'هنوز گوشه‌ای ثبت نشده', Offset(size.width / 2, size.height / 2 - 8),
          size: 14, color: Colors.black54);
      return;
    }
    final proj = LocalProjection.centroidOf(latlngs);
    final pts = corners.map((c) => proj.toLocal(c.lat, c.lng)).toList();
    final up = user == null ? null : proj.toLocal(user!.lat, user!.lng);
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    for (final p in [...pts, if (up != null) up]) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    final w = math.max(maxX - minX, 10.0);
    final h = math.max(maxY - minY, 10.0);
    const pad = 36.0;
    final sc = math.max(0.001,
        math.min((size.width - pad * 2) / w, (size.height - pad * 2) / h));
    final cx = (minX + maxX) / 2, cy = (minY + maxY) / 2;
    Offset s(Pt p) => Offset(size.width / 2 + (p.x - cx) * sc,
        size.height / 2 - (p.y - cy) * sc);

    if (pts.length >= 2) {
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final o = s(pts[i]);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      if (closed && pts.length >= 3) {
        path.close();
        canvas.drawPath(path, Paint()..color = const Color(0xFFDDEFD8));
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeJoin = StrokeJoin.round
            ..color = kDarkGreen);
      if (!closed && pts.length >= 3) {
        _dashedLine(
            canvas,
            s(pts.last),
            s(pts.first),
            Paint()
              ..color = kDarkGreen.withAlpha(140)
              ..strokeWidth = 2);
      }
    }
    for (var i = 0; i < pts.length; i++) {
      final o = s(pts[i]);
      canvas.drawCircle(o, 13, Paint()..color = kDarkGreen);
      _drawText(canvas, fa('${i + 1}'), o + const Offset(0, -8),
          size: 13, color: Colors.white, bold: true);
    }
    if (up != null) {
      final o = s(up);
      canvas.drawCircle(o, 10, Paint()..color = Colors.white);
      canvas.drawCircle(o, 7, Paint()..color = kOrange);
    }
  }

  @override
  bool shouldRepaint(covariant _BoundaryPainter old) => true;
}
