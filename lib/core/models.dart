import 'geo.dart';

class Corner {
  double lat;
  double lng;
  double accuracy; // متر
  int time; // میلی‌ثانیه از epoch

  Corner({
    required this.lat,
    required this.lng,
    required this.accuracy,
    required this.time,
  });

  Map<String, dynamic> toJson() =>
      {'lat': lat, 'lng': lng, 'acc': accuracy, 't': time};

  factory Corner.fromJson(Map<String, dynamic> j) => Corner(
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        accuracy: ((j['acc'] ?? 0) as num).toDouble(),
        time: ((j['t'] ?? 0) as num).toInt(),
      );
}

class TreePoint {
  final int seq; // شماره درخت (ترتیب پیمایش)
  final int row;
  final int indexInRow;
  final double lat;
  final double lng;
  bool planted;
  bool disabled;
  bool skipped;
  int? plantedAt;

  TreePoint({
    required this.seq,
    required this.row,
    required this.indexInRow,
    required this.lat,
    required this.lng,
    this.planted = false,
    this.disabled = false,
    this.skipped = false,
    this.plantedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': seq,
        'row': row,
        'idx': indexInRow,
        'lat': lat,
        'lng': lng,
        'planted': planted,
        'disabled': disabled,
        'skipped': skipped,
        'plantedAt': plantedAt,
      };

  factory TreePoint.fromJson(Map<String, dynamic> j) => TreePoint(
        seq: (j['id'] as num).toInt(),
        row: (j['row'] as num).toInt(),
        indexInRow: (j['idx'] as num).toInt(),
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        planted: j['planted'] == true,
        disabled: j['disabled'] == true,
        skipped: j['skipped'] == true,
        plantedAt: (j['plantedAt'] as num?)?.toInt(),
      );

  /// وضعیت متنی برای خروجی‌ها
  String get statusKey =>
      disabled ? 'disabled' : (planted ? 'planted' : (skipped ? 'skipped' : 'unplanted'));

  String get statusFa => disabled
      ? 'غیرفعال'
      : (planted ? 'کاشته شده' : (skipped ? 'ردشده' : 'کاشته نشده'));
}

class ProjectSettings {
  double rowSpacing;
  double treeSpacing;
  double margin;
  double orientation; // درجه نسبت به شمال
  double arrivalRadius; // شعاع رسیدن دقیق (متر)
  double fallbackRadius; // شعاع بزرگ‌تر وقتی دقت GPS کمتر است (متر)

  ProjectSettings({
    this.rowSpacing = 5,
    this.treeSpacing = 10,
    this.margin = 2,
    this.orientation = 0,
    this.arrivalRadius = 4,
    this.fallbackRadius = 8,
  });

  Map<String, dynamic> toJson() => {
        'rowSpacing': rowSpacing,
        'treeSpacing': treeSpacing,
        'margin': margin,
        'orientation': orientation,
        'arrivalRadius': arrivalRadius,
        'fallbackRadius': fallbackRadius,
      };

  factory ProjectSettings.fromJson(Map<String, dynamic> j) => ProjectSettings(
        rowSpacing: ((j['rowSpacing'] ?? 5) as num).toDouble(),
        treeSpacing: ((j['treeSpacing'] ?? 10) as num).toDouble(),
        margin: ((j['margin'] ?? 2) as num).toDouble(),
        orientation: ((j['orientation'] ?? 0) as num).toDouble(),
        arrivalRadius: ((j['arrivalRadius'] ?? 4) as num).toDouble(),
        fallbackRadius: ((j['fallbackRadius'] ?? 8) as num).toDouble(),
      );
}

class Project {
  String id;
  String name;
  int createdAt;
  int updatedAt;
  List<Corner> corners;
  bool boundaryDone; // مرز تأیید و ذخیره شده
  ProjectSettings settings;
  List<TreePoint> trees;
  bool layoutAccepted;
  int? currentTargetId;

  Project({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    List<Corner>? corners,
    this.boundaryDone = false,
    ProjectSettings? settings,
    List<TreePoint>? trees,
    this.layoutAccepted = false,
    this.currentTargetId,
  })  : corners = corners ?? [],
        settings = settings ?? ProjectSettings(),
        trees = trees ?? [];

  List<LatLng> get cornerLatLngs =>
      corners.map((c) => LatLng(c.lat, c.lng)).toList();

  LocalProjection get projection => LocalProjection.centroidOf(cornerLatLngs);

  List<Pt> get localBoundary {
    final p = projection;
    return corners.map((c) => p.toLocal(c.lat, c.lng)).toList();
  }

  double get area => corners.length >= 3 ? polygonArea(localBoundary) : 0;
  double get perimeter =>
      corners.length >= 3 ? polygonPerimeter(localBoundary) : 0;

  int get totalPoints => trees.where((t) => !t.disabled).length;
  int get plantedCount => trees.where((t) => !t.disabled && t.planted).length;
  int get remainingCount => totalPoints - plantedCount;
  double get percent => totalPoints == 0 ? 0 : plantedCount * 100.0 / totalPoints;

  TreePoint? treeById(int? id) {
    if (id == null) return null;
    for (final t in trees) {
      if (t.seq == id) return t;
    }
    return null;
  }

  /// درخت بعدی برای کاشت: ابتدا درخت‌های ردنشده بعد از [fromSeq]،
  /// سپس ردنشده‌های قبل از آن، و در آخر درخت‌های ردشده.
  TreePoint? nextTarget(int fromSeq) {
    final cands = trees.where((t) => !t.disabled && !t.planted).toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    if (cands.isEmpty) return null;
    for (final t in cands) {
      if (!t.skipped && t.seq > fromSeq) return t;
    }
    for (final t in cands) {
      if (!t.skipped) return t;
    }
    for (final t in cands) {
      if (t.seq > fromSeq) return t;
    }
    return cands.first;
  }

  TreePoint? previousTarget(int fromSeq) {
    final cands = trees.where((t) => !t.disabled).toList()
      ..sort((a, b) => b.seq.compareTo(a.seq));
    for (final t in cands) {
      if (t.seq < fromSeq) return t;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'format': 'baghneshan',
        'version': 1,
        'id': id,
        'name': name,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'corners': corners.map((c) => c.toJson()).toList(),
        'boundaryDone': boundaryDone,
        'settings': settings.toJson(),
        'trees': trees.map((t) => t.toJson()).toList(),
        'layoutAccepted': layoutAccepted,
        'currentTargetId': currentTargetId,
      };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: j['id'] as String,
        name: (j['name'] ?? 'پروژه') as String,
        createdAt: ((j['createdAt'] ?? 0) as num).toInt(),
        updatedAt: ((j['updatedAt'] ?? 0) as num).toInt(),
        corners: ((j['corners'] ?? []) as List)
            .map((e) => Corner.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        boundaryDone: j['boundaryDone'] == true,
        settings: j['settings'] == null
            ? ProjectSettings()
            : ProjectSettings.fromJson(
                Map<String, dynamic>.from(j['settings'] as Map)),
        trees: ((j['trees'] ?? []) as List)
            .map((e) => TreePoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        layoutAccepted: j['layoutAccepted'] == true,
        currentTargetId: (j['currentTargetId'] as num?)?.toInt(),
      );
}
