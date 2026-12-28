import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/geo.dart';
import '../core/models.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';

/// تنظیم فاصله کاشت، تولید نقاط، پیش‌نمایش و غیرفعال‌کردن نقاط مانع‌دار.
class SpacingScreen extends StatefulWidget {
  final Project project;
  const SpacingScreen({super.key, required this.project});

  @override
  State<SpacingScreen> createState() => _SpacingScreenState();
}

class _SpacingScreenState extends State<SpacingScreen> {
  late final TextEditingController rowCtl;
  late final TextEditingController treeCtl;
  late final TextEditingController marginCtl;
  late final TextEditingController orientCtl;
  late final TextEditingController radiusCtl;
  late final TextEditingController fallbackCtl;

  /// پیش‌نمایش نمایش‌داده‌شده؛ تا زمان «تأیید چیدمان» روی پروژه اعمال نمی‌شود
  /// (مگر چیدمان قبلاً تأیید شده باشد که همان روی پروژه است).
  late Project preview;
  bool generated = false;
  String? error;

  Project get p => widget.project;

  @override
  void initState() {
    super.initState();
    final s = p.settings;
    rowCtl = TextEditingController(text: fmtNum(s.rowSpacing));
    treeCtl = TextEditingController(text: fmtNum(s.treeSpacing));
    marginCtl = TextEditingController(text: fmtNum(s.margin));
    orientCtl = TextEditingController(text: fmtNum(s.orientation));
    radiusCtl = TextEditingController(text: fmtNum(s.arrivalRadius));
    fallbackCtl = TextEditingController(text: fmtNum(s.fallbackRadius));
    preview = _clone(p);
    generated = p.trees.isNotEmpty;
  }

  @override
  void dispose() {
    for (final c in [rowCtl, treeCtl, marginCtl, orientCtl, radiusCtl, fallbackCtl]) {
      c.dispose();
    }
    super.dispose();
  }

  Project _clone(Project src) => Project.fromJson(src.toJson());

  double? _val(TextEditingController c) => parseNum(c.text);

  void _setOrientation(double v) {
    setState(() => orientCtl.text = fmtNum(v));
  }

  void _generate() {
    final row = _val(rowCtl);
    final tree = _val(treeCtl);
    final margin = _val(marginCtl);
    final orient = _val(orientCtl);
    String? err;
    if (row == null || row < 0.5) {
      err = 'فاصله بین ردیف‌ها باید حداقل ۰٫۵ متر باشد.';
    } else if (tree == null || tree < 0.5) {
      err = 'فاصله درخت‌ها باید حداقل ۰٫۵ متر باشد.';
    } else if (margin == null || margin < 0) {
      err = 'فاصله از مرز نمی‌تواند منفی باشد.';
    } else if (orient == null) {
      err = 'زاویه ردیف‌ها را به‌صورت عدد وارد کنید.';
    }
    if (err != null) {
      setState(() => error = err);
      return;
    }
    try {
      final gen = generatePlantingPoints(
        corners: p.cornerLatLngs,
        rowSpacing: row!,
        treeSpacing: tree!,
        margin: margin!,
        orientationDeg: ((orient! % 180) + 180) % 180,
      );
      final pv = _clone(p);
      pv.settings.rowSpacing = row;
      pv.settings.treeSpacing = tree;
      pv.settings.margin = margin;
      pv.settings.orientation = ((orient % 180) + 180) % 180;
      pv.trees = gen
          .map((g) => TreePoint(
              seq: g.seq, row: g.row, indexInRow: g.indexInRow, lat: g.lat, lng: g.lng))
          .toList();
      setState(() {
        preview = pv;
        generated = true;
        error = gen.isEmpty
            ? 'با این تنظیمات هیچ نقطه‌ای داخل زمین جا نشد. فاصله‌ها یا حاشیه را کمتر کنید.'
            : null;
      });
    } on LayoutTooLargeException {
      setState(() => error =
          'تعداد نقاط بسیار زیاد می‌شود. فاصله‌ها را بیشتر کنید.');
    } catch (e) {
      setState(() => error = 'خطا در محاسبه: $e');
    }
  }

  Future<void> _accept() async {
    final hasProgress = p.trees.any((t) => t.planted);
    final changedLayout = p.trees.length != preview.trees.length ||
        p.settings.rowSpacing != preview.settings.rowSpacing ||
        p.settings.treeSpacing != preview.settings.treeSpacing ||
        p.settings.margin != preview.settings.margin ||
        p.settings.orientation != preview.settings.orientation;
    if (hasProgress && changedLayout) {
      final ok = await confirmDialog(
        context,
        'چیدمان جدید',
        'با تأیید چیدمان جدید، وضعیت کاشت درخت‌های قبلی پاک می‌شود. ادامه می‌دهید؟',
        yes: 'ادامه',
      );
      if (!ok) return;
    }
    final r = _val(radiusCtl);
    final f = _val(fallbackCtl);
    p.settings = preview.settings;
    if (r != null && r >= 1 && r <= 50) p.settings.arrivalRadius = r;
    if (f != null && f >= p.settings.arrivalRadius && f <= 100) {
      p.settings.fallbackRadius = f;
    } else if (p.settings.fallbackRadius < p.settings.arrivalRadius) {
      p.settings.fallbackRadius = p.settings.arrivalRadius * 2;
    }
    p.trees = preview.trees;
    p.layoutAccepted = true;
    if (changedLayout) p.currentTargetId = null;
    await appState.save(p);
    if (mounted) {
      snack(context, 'چیدمان ذخیره شد. می‌توانید به «راهنمای کاشت» بروید.');
      Navigator.pop(context);
    }
  }

  Widget _field(String label, TextEditingController c, String unit, {String? help}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 18),
        decoration: InputDecoration(
          labelText: label,
          suffixText: unit,
          helperText: help,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = preview.trees.where((t) => !t.disabled).length;
    final rows = preview.trees.isEmpty
        ? 0
        : preview.trees.map((t) => t.row).reduce((a, b) => a > b ? a : b);
    final orient = _val(orientCtl) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیم فاصله کاشت')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              color: kOrange.withAlpha(25),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'مقادیر پیش‌فرض (ردیف ۵ متر، درخت ۱۰ متر، حاشیه ۲ متر) فقط نمونه‌اند و برای همه گونه‌های درخت مناسب نیستند. '
                  'فاصله مناسب را بر اساس نوع درخت، خاک و روش باغداری خودتان وارد کنید.',
                  style: TextStyle(fontSize: 14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _field('فاصله بین ردیف‌ها', rowCtl, 'متر'),
            _field('فاصله درخت‌ها در هر ردیف', treeCtl, 'متر'),
            _field('حداقل فاصله از مرز زمین', marginCtl, 'متر'),
            _field('زاویه ردیف‌ها نسبت به شمال', orientCtl, 'درجه',
                help: '۰ = ردیف‌ها شمال–جنوب، ۹۰ = ردیف‌ها شرق–غرب'),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _setOrientation(0),
                  icon: const Icon(Icons.swap_vert),
                  label: const Text('شمال–جنوب'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _setOrientation(90),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('شرق–غرب'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                ),
              ),
            ]),
            Slider(
              value: (orient % 180).clamp(0.0, 179.0).toDouble(),
              min: 0,
              max: 179,
              divisions: 179,
              label: fa(orient.toStringAsFixed(0)),
              onChanged: (v) => setState(() => orientCtl.text = v.toStringAsFixed(0)),
            ),
            const Divider(),
            const Text('تنظیمات رسیدن به درخت',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _field('شعاع رسیدن دقیق', radiusCtl, 'متر',
                help: 'وقتی خطای GPS از این مقدار کمتر باشد استفاده می‌شود. GPS گوشی معمولاً ۳ تا ۸ متر خطا دارد.'),
            _field('شعاع رسیدن تقریبی (دقت کمتر)', fallbackCtl, 'متر',
                help: 'وقتی خطای GPS بیشتر از شعاع دقیق باشد، رسیدن فقط به‌صورت «تقریبی» تأیید می‌شود.'),
            const SizedBox(height: 4),
            BigButton(
              label: generated ? 'تولید دوباره نقاط' : 'تولید نقاط کاشت',
              icon: Icons.auto_fix_high,
              onPressed: _generate,
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: const TextStyle(color: kRed, fontSize: 15)),
              ),
            if (generated && preview.trees.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                elevation: 0,
                color: kGreen.withAlpha(30),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('کل درخت‌های ممکن: ${fa('${preview.trees.length}')}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      Text('تعداد ردیف: ${fa('$rows')}'),
                      Text('نقاط فعال: ${fa('$active')}   غیرفعال: ${fa('${preview.trees.length - active}')}'),
                      const SizedBox(height: 4),
                      const Text(
                          'روی هر درخت بزنید تا در صورت وجود مانع (چاه، جاده، سنگ، درخت موجود) غیرفعال شود.',
                          style: TextStyle(fontSize: 13, color: Colors.black54)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 380,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: OrchardMap(
                    project: preview,
                    onTreeTap: (t) {
                      setState(() {
                        t.disabled = !t.disabled;
                        if (t.disabled) t.planted = false;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              BigButton(
                label: 'تأیید چیدمان و ذخیره',
                icon: Icons.check_circle,
                color: kDarkGreen,
                onPressed: active == 0 ? null : _accept,
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
