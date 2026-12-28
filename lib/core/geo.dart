import 'dart:math' as math;

/// نقطه جغرافیایی (درجه).
class LatLng {
  final double lat;
  final double lng;
  const LatLng(this.lat, this.lng);
}

/// نقطه در دستگاه مختصات محلی بر حسب متر (x = شرق، y = شمال).
class Pt {
  final double x;
  final double y;
  const Pt(this.x, this.y);
}

/// تبدیل بین مختصات جغرافیایی و دستگاه متری محلی حول یک مبدأ.
/// برای زمین‌های کوچک (چند کیلومتر) دقت تبدیل بسیار بالاتر از دقت GPS گوشی است.
class LocalProjection {
  final double lat0;
  final double lng0;
  late final double _mPerDegLat;
  late final double _mPerDegLng;

  LocalProjection(this.lat0, this.lng0) {
    final p = lat0 * math.pi / 180.0;
    // فرمول‌های استاندارد طول یک درجه روی WGS84
    _mPerDegLat = 111132.92 -
        559.82 * math.cos(2 * p) +
        1.175 * math.cos(4 * p) -
        0.0023 * math.cos(6 * p);
    _mPerDegLng = 111412.84 * math.cos(p) -
        93.5 * math.cos(3 * p) +
        0.118 * math.cos(5 * p);
  }

  factory LocalProjection.centroidOf(List<LatLng> pts) {
    if (pts.isEmpty) return LocalProjection(0, 0);
    double sa = 0, so = 0;
    for (final p in pts) {
      sa += p.lat;
      so += p.lng;
    }
    return LocalProjection(sa / pts.length, so / pts.length);
  }

  Pt toLocal(double lat, double lng) =>
      Pt((lng - lng0) * _mPerDegLng, (lat - lat0) * _mPerDegLat);

  LatLng toLatLng(Pt p) =>
      LatLng(lat0 + p.y / _mPerDegLat, lng0 + p.x / _mPerDegLng);
}

/// فاصله دو نقطه جغرافیایی بر حسب متر (هاورساین).
double haversine(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371008.8;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

/// زاویه حرکت از نقطه ۱ به نقطه ۲ نسبت به شمال، ۰ تا ۳۶۰ درجه (ساعتگرد).
double bearingDeg(double lat1, double lng1, double lat2, double lng2) {
  final p1 = lat1 * math.pi / 180;
  final p2 = lat2 * math.pi / 180;
  final dl = (lng2 - lng1) * math.pi / 180;
  final y = math.sin(dl) * math.cos(p2);
  final x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

// ---------------------------------------------------------------------------
// هندسه چندضلعی (همه‌چیز بر حسب متر)
// ---------------------------------------------------------------------------

/// مساحت با فرمول شولیس (مثبت).
double polygonArea(List<Pt> poly) {
  double s = 0;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    s += a.x * b.y - b.x * a.y;
  }
  return s.abs() / 2;
}

double polygonPerimeter(List<Pt> poly) {
  double s = 0;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    s += math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
  }
  return s;
}

double _cross(Pt o, Pt a, Pt b) =>
    (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

/// آیا دو پاره‌خط یکدیگر را (به‌طور واقعی) قطع می‌کنند؟
bool segmentsIntersect(Pt p1, Pt p2, Pt p3, Pt p4) {
  final d1 = _cross(p3, p4, p1);
  final d2 = _cross(p3, p4, p2);
  final d3 = _cross(p1, p2, p3);
  final d4 = _cross(p1, p2, p4);
  if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
      ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
    return true;
  }
  bool onSeg(Pt a, Pt b, Pt c) =>
      math.min(a.x, b.x) <= c.x &&
      c.x <= math.max(a.x, b.x) &&
      math.min(a.y, b.y) <= c.y &&
      c.y <= math.max(a.y, b.y);
  const e = 1e-9;
  if (d1.abs() < e && onSeg(p3, p4, p1)) return true;
  if (d2.abs() < e && onSeg(p3, p4, p2)) return true;
  if (d3.abs() < e && onSeg(p1, p2, p3)) return true;
  if (d4.abs() < e && onSeg(p1, p2, p4)) return true;
  return false;
}

/// آیا چندضلعی خودتقاطع است؟ (اضلاع مجاور نادیده گرفته می‌شوند)
bool hasSelfIntersection(List<Pt> poly) {
  final n = poly.length;
  if (n < 4) return false;
  for (var i = 0; i < n; i++) {
    final a1 = poly[i];
    final a2 = poly[(i + 1) % n];
    for (var j = i + 1; j < n; j++) {
      if (j == i) continue;
      if ((j + 1) % n == i || (i + 1) % n == j) continue; // مجاور
      final b1 = poly[j];
      final b2 = poly[(j + 1) % n];
      if (segmentsIntersect(a1, a2, b1, b2)) return true;
    }
  }
  return false;
}

/// آزمون نقطه درون چندضلعی (پرتو).
bool pointInPolygon(Pt p, List<Pt> poly) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i];
    final b = poly[j];
    if ((a.y > p.y) != (b.y > p.y)) {
      final xi = (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x;
      if (p.x < xi) inside = !inside;
    }
  }
  return inside;
}

double distPointToSegment(Pt p, Pt a, Pt b) {
  final dx = b.x - a.x;
  final dy = b.y - a.y;
  final len2 = dx * dx + dy * dy;
  double t = 0;
  if (len2 > 0) {
    t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2;
    t = t.clamp(0.0, 1.0);
  }
  final cx = a.x + t * dx;
  final cy = a.y + t * dy;
  return math.sqrt(math.pow(p.x - cx, 2) + math.pow(p.y - cy, 2));
}

/// کمترین فاصله نقطه تا هر ضلع مرز.
double distToBoundary(Pt p, List<Pt> poly) {
  var best = double.infinity;
  for (var i = 0; i < poly.length; i++) {
    final d = distPointToSegment(p, poly[i], poly[(i + 1) % poly.length]);
    if (d < best) best = d;
  }
  return best;
}

// ---------------------------------------------------------------------------
// اعتبارسنجی مرز
// ---------------------------------------------------------------------------

enum IssueLevel { error, warning }

class BoundaryIssue {
  final IssueLevel level;
  final String message;
  const BoundaryIssue(this.level, this.message);
}

class BoundaryReport {
  final double area; // متر مربع
  final double perimeter; // متر
  final List<BoundaryIssue> issues;
  const BoundaryReport(this.area, this.perimeter, this.issues);

  bool get hasErrors => issues.any((i) => i.level == IssueLevel.error);
}

/// بررسی مرز. [accuracies] دقت GPS هر گوشه (متر) است و می‌تواند خالی باشد.
BoundaryReport validateBoundary(
  List<LatLng> corners, {
  List<double> accuracies = const [],
  double duplicateMeters = 1.0,
  double jumpMeters = 5000.0,
  double poorAccuracy = 15.0,
}) {
  final issues = <BoundaryIssue>[];
  if (corners.length < 3) {
    issues.add(const BoundaryIssue(
        IssueLevel.error, 'حداقل سه گوشه لازم است.'));
    return BoundaryReport(0, 0, issues);
  }
  final proj = LocalProjection.centroidOf(corners);
  final poly = corners.map((c) => proj.toLocal(c.lat, c.lng)).toList();
  final n = poly.length;

  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final d = math.sqrt(math.pow(poly[i].x - poly[j].x, 2) +
          math.pow(poly[i].y - poly[j].y, 2));
      if (d < duplicateMeters) {
        issues.add(BoundaryIssue(IssueLevel.warning,
            'گوشه ${i + 1} و گوشه ${j + 1} تقریباً یک نقطه‌اند (فاصله کمتر از ${duplicateMeters.toStringAsFixed(0)} متر).'));
      }
    }
  }
  for (var i = 0; i < n; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % n];
    final d = math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
    if (d > jumpMeters) {
      issues.add(BoundaryIssue(IssueLevel.error,
          'فاصله گوشه ${i + 1} تا ${(i + 1) % n + 1} حدود ${(d / 1000).toStringAsFixed(1)} کیلومتر است؛ احتمالاً پرش غیرعادی GPS رخ داده است.'));
    }
  }
  if (hasSelfIntersection(poly)) {
    issues.add(const BoundaryIssue(IssueLevel.error,
        'مرز خودش را قطع می‌کند (ترتیب گوشه‌ها درست نیست). ترتیب را اصلاح کنید.'));
  }
  final area = polygonArea(poly);
  final per = polygonPerimeter(poly);
  if (area < 1.0) {
    issues.add(const BoundaryIssue(
        IssueLevel.error, 'مساحت زمین تقریباً صفر است؛ گوشه‌ها روی یک خط‌اند.'));
  }
  for (var i = 0; i < accuracies.length && i < n; i++) {
    if (accuracies[i] > poorAccuracy) {
      issues.add(BoundaryIssue(IssueLevel.warning,
          'دقت GPS گوشه ${i + 1} ضعیف بود (حدود ${accuracies[i].toStringAsFixed(0)} متر). بهتر است دوباره ثبت شود.'));
    }
  }
  return BoundaryReport(area, per, issues);
}

// ---------------------------------------------------------------------------
// تولید نقاط کاشت
// ---------------------------------------------------------------------------

class GeneratedTree {
  final int seq; // شماره درخت به ترتیب پیمایش (ماریچ)
  final int row; // شماره ردیف از ۱
  final int indexInRow; // شماره درخت در ردیف از ۱
  final double lat;
  final double lng;
  const GeneratedTree(this.seq, this.row, this.indexInRow, this.lat, this.lng);
}

class LayoutTooLargeException implements Exception {
  final int estimated;
  LayoutTooLargeException(this.estimated);
  @override
  String toString() => 'تعداد نقاط بیش از حد است ($estimated).';
}

const int kMaxTrees = 20000;

/// نقاط کاشت را تولید می‌کند.
///
/// [orientationDeg]: جهت ردیف‌ها نسبت به شمال (۰ = ردیف‌ها شمال–جنوب،
/// ۹۰ = ردیف‌ها شرق–غرب).
/// هر نقطه باید داخل مرز باشد و فاصله‌اش تا نزدیک‌ترین ضلع مرز
/// حداقل [margin] متر باشد (آزمون فاصله واقعی از اضلاع، نه فقط درون‌بودن).
/// ترتیب شماره‌گذاری ماریچ است: ردیف اول از ابتدا، ردیف دوم برعکس، ...
List<GeneratedTree> generatePlantingPoints({
  required List<LatLng> corners,
  required double rowSpacing,
  required double treeSpacing,
  required double margin,
  required double orientationDeg,
}) {
  if (corners.length < 3) return [];
  if (rowSpacing <= 0 || treeSpacing <= 0) {
    throw ArgumentError('فاصله‌ها باید بزرگ‌تر از صفر باشند.');
  }
  final m = margin < 0 ? 0.0 : margin;
  final proj = LocalProjection.centroidOf(corners);
  final poly = corners.map((c) => proj.toLocal(c.lat, c.lng)).toList();

  final th = orientationDeg * math.pi / 180.0;
  // بردار جهت ردیف (شرق، شمال) و بردار عمود بر آن
  final dx = math.sin(th), dy = math.cos(th);
  final nx = math.cos(th), ny = -math.sin(th);

  double umin = double.infinity, umax = -double.infinity;
  double vmin = double.infinity, vmax = -double.infinity;
  for (final p in poly) {
    final u = p.x * dx + p.y * dy;
    final v = p.x * nx + p.y * ny;
    umin = math.min(umin, u);
    umax = math.max(umax, u);
    vmin = math.min(vmin, v);
    vmax = math.max(vmax, v);
  }

  final rowsEstimate = ((vmax - vmin) / rowSpacing).ceil() + 1;
  final perRowEstimate = ((umax - umin) / treeSpacing).ceil() + 1;
  if (rowsEstimate * perRowEstimate > kMaxTrees * 4) {
    throw LayoutTooLargeException(rowsEstimate * perRowEstimate);
  }

  final out = <GeneratedTree>[];
  var seq = 0;
  var rowNo = 0;
  const eps = 1e-6;
  for (var k = 0;; k++) {
    final v = vmin + m + k * rowSpacing;
    if (v > vmax - m + eps) break;
    // نقاط این ردیف
    final rowPts = <Pt>[];
    for (var j = 0;; j++) {
      final u = umin + m + j * treeSpacing;
      if (u > umax - m + eps) break;
      final p = Pt(u * dx + v * nx, u * dy + v * ny);
      if (!pointInPolygon(p, poly)) continue;
      // تحمل ۱ میلی‌متر فقط برای خطای گرد کردن اعشار؛ بسیار کمتر از خطای GPS
      if (distToBoundary(p, poly) < m - 1e-3) continue;
      rowPts.add(p);
    }
    if (rowPts.isEmpty) continue;
    rowNo++;
    final ordered = rowNo.isOdd ? rowPts : rowPts.reversed.toList();
    for (var i = 0; i < ordered.length; i++) {
      seq++;
      final ll = proj.toLatLng(ordered[i]);
      out.add(GeneratedTree(seq, rowNo, i + 1, ll.lat, ll.lng));
      if (out.length > kMaxTrees) throw LayoutTooLargeException(out.length);
    }
  }
  return out;
}

/// نام فارسی جهت (۸ جهت اصلی).
String cardinalFa(double bearing) {
  const names = [
    'شمال',
    'شمال شرقی',
    'شرق',
    'جنوب شرقی',
    'جنوب',
    'جنوب غربی',
    'غرب',
    'شمال غربی'
  ];
  final i = ((bearing % 360) / 45).round() % 8;
  return names[i];
}
