import 'package:flutter_test/flutter_test.dart';
import 'package:baghneshan/core/geo.dart';
import 'package:baghneshan/core/models.dart';

/// مستطیل تقریباً 100×60 متر حوالی عرض ۳۵ (فقط برای تست؛ مختصات واقعی کاربر نیست).
List<LatLng> rect(double wM, double hM, {double lat0 = 35.0, double lng0 = 51.0}) {
  final proj = LocalProjection(lat0, lng0);
  return [
    proj.toLatLng(Pt(0, 0)),
    proj.toLatLng(Pt(wM, 0)),
    proj.toLatLng(Pt(wM, hM)),
    proj.toLatLng(Pt(0, hM)),
  ];
}

void main() {
  test('haversine ~ 1 درجه عرض ≈ 111.2 کیلومتر', () {
    final d = haversine(35, 51, 36, 51);
    expect(d, closeTo(111195, 300));
  });

  test('bearing شمال/شرق', () {
    expect(bearingDeg(35, 51, 36, 51), closeTo(0, 0.01));
    expect(bearingDeg(35, 51, 35, 52), closeTo(90, 0.6));
  });

  test('رفت‌وبرگشت تصویر محلی', () {
    final pr = LocalProjection(35.5, 51.3);
    final p = pr.toLocal(35.5004, 51.3006);
    final b = pr.toLatLng(p);
    expect(b.lat, closeTo(35.5004, 1e-9));
    expect(b.lng, closeTo(51.3006, 1e-9));
  });

  test('فاصله محلی با هاورساین هم‌خوان است', () {
    final pr = LocalProjection(35.0, 51.0);
    final a = pr.toLatLng(Pt(0, 0));
    final b = pr.toLatLng(Pt(60, 80));
    expect(haversine(a.lat, a.lng, b.lat, b.lng), closeTo(100, 0.3));
  });

  test('مساحت و محیط مستطیل', () {
    final c = rect(100, 60);
    final pr = LocalProjection.centroidOf(c);
    final poly = c.map((e) => pr.toLocal(e.lat, e.lng)).toList();
    expect(polygonArea(poly), closeTo(6000, 15));
    expect(polygonPerimeter(poly), closeTo(320, 1));
  });

  test('خودتقاطعی پاپیونی تشخیص داده می‌شود', () {
    final bow = [Pt(0, 0), Pt(10, 10), Pt(10, 0), Pt(0, 10)];
    expect(hasSelfIntersection(bow), isTrue);
    final ok = [Pt(0, 0), Pt(10, 0), Pt(10, 10), Pt(0, 10)];
    expect(hasSelfIntersection(ok), isFalse);
  });

  test('اعتبارسنجی: کمتر از سه گوشه، تکراری، پرش', () {
    expect(validateBoundary([LatLng(35, 51), LatLng(35.001, 51)]).hasErrors, isTrue);
    final dup = [...rect(100, 60), LatLng(35.0, 51.0)];
    final r = validateBoundary(dup);
    expect(r.issues.any((i) => i.message.contains('یک نقطه')), isTrue);
    final far = [LatLng(35, 51), LatLng(35.001, 51), LatLng(36.5, 52)];
    expect(validateBoundary(far).hasErrors, isTrue);
  });

  test('اعتبارسنجی: دقت ضعیف هشدار می‌دهد', () {
    final r = validateBoundary(rect(100, 60), accuracies: [3, 4, 30, 5]);
    expect(r.issues.any((i) => i.message.contains('ضعیف')), isTrue);
    expect(r.hasErrors, isFalse);
  });

  test('نقطه درون چندضلعی و فاصله تا مرز', () {
    final sq = [Pt(0, 0), Pt(10, 0), Pt(10, 10), Pt(0, 10)];
    expect(pointInPolygon(Pt(5, 5), sq), isTrue);
    expect(pointInPolygon(Pt(15, 5), sq), isFalse);
    expect(distToBoundary(Pt(5, 5), sq), closeTo(5, 1e-9));
    expect(distToBoundary(Pt(1, 5), sq), closeTo(1, 1e-9));
  });

  test('تولید نقاط: تعداد برای مستطیل ۱۰۰×۶۰ با پیش‌فرض‌ها', () {
    final c = rect(100, 60);
    final pts = generatePlantingPoints(
      corners: c,
      rowSpacing: 5,
      treeSpacing: 10,
      margin: 2,
      orientationDeg: 0,
    );
    // ردیف‌ها شمال-جنوب (طول ۶۰ در جهت شمال): عرض ۱۰۰-۴=۹۶ → ۹۶/۵ => ۲۰ ردیف
    // طول ۶۰-۴=۵۶ → ۵۶/۱۰ => ۶ درخت در هر ردیف
    expect(pts.length, 20 * 6);
  });

  test('همه نقاط داخل و با فاصله حداقل از مرز', () {
    final c = [
      ...rect(120, 80),
    ];
    // یک چندضلعی L شکل ناهمگون
    final pr = LocalProjection(35, 51);
    final l = [
      Pt(0, 0), Pt(120, 0), Pt(120, 40), Pt(60, 40), Pt(60, 90), Pt(0, 90)
    ].map(pr.toLatLng).toList();
    for (final corners in [c, l]) {
      for (final angle in [0.0, 90.0, 33.0, 135.0]) {
        final pts = generatePlantingPoints(
          corners: corners,
          rowSpacing: 5,
          treeSpacing: 7,
          margin: 3,
          orientationDeg: angle,
        );
        expect(pts, isNotEmpty);
        final proj = LocalProjection.centroidOf(corners);
        final poly = corners.map((e) => proj.toLocal(e.lat, e.lng)).toList();
        for (final t in pts) {
          final p = proj.toLocal(t.lat, t.lng);
          expect(pointInPolygon(p, poly), isTrue, reason: 'خارج از زمین، زاویه $angle');
          expect(distToBoundary(p, poly), greaterThanOrEqualTo(3 - 2e-3),
              reason: 'نزدیک‌تر از حاشیه، زاویه $angle');
        }
      }
    }
  });

  test('بدون تکرار و بدون هم‌پوشانی؛ شماره‌گذاری ردیف/درخت درست', () {
    final pts = generatePlantingPoints(
      corners: rect(100, 60),
      rowSpacing: 5,
      treeSpacing: 10,
      margin: 2,
      orientationDeg: 90,
    );
    final pr = LocalProjection(35, 51);
    final xy = pts.map((t) => pr.toLocal(t.lat, t.lng)).toList();
    for (var i = 0; i < xy.length; i++) {
      for (var j = i + 1; j < xy.length; j++) {
        final dx = xy[i].x - xy[j].x, dy = xy[i].y - xy[j].y;
        expect(dx * dx + dy * dy, greaterThan(4.0)); // فاصله > 2 متر
      }
    }
    for (var i = 0; i < pts.length; i++) {
      expect(pts[i].seq, i + 1);
      expect(pts[i].row, greaterThanOrEqualTo(1));
      expect(pts[i].indexInRow, greaterThanOrEqualTo(1));
    }
    final rows = pts.map((t) => t.row).toSet();
    expect(rows.length, 12); // ۶۰-۴=۵۶ → ۵۶/۵ => ۱۲ ردیف
  });

  test('حاشیه بزرگ‌تر از زمین: هیچ نقطه‌ای ساخته نمی‌شود', () {
    final pts = generatePlantingPoints(
      corners: rect(10, 10),
      rowSpacing: 2,
      treeSpacing: 2,
      margin: 6,
      orientationDeg: 0,
    );
    expect(pts, isEmpty);
  });

  test('فاصله نامعتبر خطا می‌دهد و تعداد خیلی زیاد رد می‌شود', () {
    expect(
        () => generatePlantingPoints(
            corners: rect(10, 10),
            rowSpacing: 0,
            treeSpacing: 1,
            margin: 0,
            orientationDeg: 0),
        throwsArgumentError);
    expect(
        () => generatePlantingPoints(
            corners: rect(5000, 5000),
            rowSpacing: 1,
            treeSpacing: 1,
            margin: 0,
            orientationDeg: 0),
        throwsA(isA<LayoutTooLargeException>()));
  });

  test('ماریچ: ردیف دوم برعکس شماره‌گذاری می‌شود', () {
    final pts = generatePlantingPoints(
      corners: rect(60, 40),
      rowSpacing: 10,
      treeSpacing: 10,
      margin: 2,
      orientationDeg: 90,
    );
    final r1 = pts.where((t) => t.row == 1).toList();
    final r2 = pts.where((t) => t.row == 2).toList();
    expect(r1.length, greaterThan(1));
    // آخر ردیف ۱ و اول ردیف ۲ باید نزدیک هم باشند
    final last1 = r1.last, first2 = r2.first;
    expect(haversine(last1.lat, last1.lng, first2.lat, first2.lng), lessThan(11));
  });

  test('مدل: پشتیبان JSON رفت‌وبرگشت و آمار پیشرفت', () {
    final pts = generatePlantingPoints(
      corners: rect(60, 40),
      rowSpacing: 10,
      treeSpacing: 10,
      margin: 2,
      orientationDeg: 0,
    );
    final p = Project(id: 'a1', name: 'باغ تست', createdAt: 1, updatedAt: 2);
    p.corners = rect(60, 40)
        .map((c) => Corner(lat: c.lat, lng: c.lng, accuracy: 3, time: 1))
        .toList();
    p.boundaryDone = true;
    p.trees = pts
        .map((g) => TreePoint(
            seq: g.seq, row: g.row, indexInRow: g.indexInRow, lat: g.lat, lng: g.lng))
        .toList();
    p.layoutAccepted = true;
    p.trees[0].planted = true;
    p.trees[1].disabled = true;
    final q = Project.fromJson(p.toJson());
    expect(q.name, 'باغ تست');
    expect(q.trees.length, p.trees.length);
    expect(q.trees[0].planted, isTrue);
    expect(q.trees[1].disabled, isTrue);
    expect(q.totalPoints, p.trees.length - 1);
    expect(q.plantedCount, 1);
    expect(q.remainingCount, p.trees.length - 2);
  });

  test('درخت بعدی: ردشده‌ها آخر می‌روند و کاشته‌شده‌ها نادیده گرفته می‌شوند', () {
    final p = Project(id: 'b', name: 'x', createdAt: 0, updatedAt: 0);
    p.trees = [
      for (var i = 1; i <= 4; i++)
        TreePoint(seq: i, row: 1, indexInRow: i, lat: 35, lng: 51 + i * 1e-4),
    ];
    p.trees[0].planted = true;
    p.trees[1].skipped = true;
    expect(p.nextTarget(1)!.seq, 3);
    p.trees[2].planted = true;
    p.trees[3].planted = true;
    expect(p.nextTarget(3)!.seq, 2); // فقط ردشده مانده
    p.trees[1].planted = true;
    expect(p.nextTarget(1), isNull);
  });
}
