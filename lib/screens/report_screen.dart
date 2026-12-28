import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/export.dart';
import '../core/models.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';

/// گزارش پیشرفت و خروجی‌ها.
class ReportScreen extends StatelessWidget {
  final Project project;
  const ReportScreen({super.key, required this.project});

  Future<void> _run(BuildContext context, Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {
      if (context.mounted) snack(context, 'خروجی گرفتن انجام نشد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final p = project;
        final hasTrees = p.trees.isNotEmpty;
        return Scaffold(
          appBar: AppBar(title: const Text('گزارش پیشرفت')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(p.name,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                if (hasTrees) ...[
                  Text('پیشرفت کاشت: ${fa(p.percent.toStringAsFixed(1))}٪',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: p.totalPoints == 0 ? 0 : p.plantedCount / p.totalPoints,
                    minHeight: 14,
                    color: kGreen,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  const SizedBox(height: 12),
                ],
                StatTile(
                    label: 'مساحت کل زمین',
                    value: p.boundaryDone ? formatArea(p.area) : '—',
                    icon: Icons.crop_square),
                StatTile(
                    label: 'محیط زمین',
                    value: p.boundaryDone ? formatMeters(p.perimeter) : '—',
                    icon: Icons.polyline),
                StatTile(
                    label: 'کل نقاط کاشت',
                    value: hasTrees ? fa('${p.totalPoints}') : '—',
                    icon: Icons.grid_on),
                StatTile(
                    label: 'درخت‌های کاشته‌شده',
                    value: hasTrees ? fa('${p.plantedCount}') : '—',
                    icon: Icons.check_circle),
                StatTile(
                    label: 'درخت‌های باقی‌مانده',
                    value: hasTrees ? fa('${p.remainingCount}') : '—',
                    icon: Icons.park_outlined,
                    color: kBlue),
                StatTile(
                    label: 'فاصله ردیف‌ها / فاصله درخت‌ها',
                    value:
                        '${fa(fmtNum(p.settings.rowSpacing))} / ${fa(fmtNum(p.settings.treeSpacing))} متر',
                    icon: Icons.straighten,
                    color: kDarkGreen),
                const SizedBox(height: 14),
                if (!hasTrees)
                  const Text('هنوز محل کاشت طراحی نشده است؛ خروجی CSV و KML پس از طراحی ممکن است.',
                      style: TextStyle(color: Colors.black54)),
                const Text('خروجی و پشتیبان',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                BigButton(
                  label: 'خلاصه متنی (اشتراک‌گذاری)',
                  icon: Icons.share,
                  height: 56,
                  onPressed: () => _run(context, () => shareSummary(p)),
                ),
                const SizedBox(height: 8),
                BigButton(
                  label: 'خروجی CSV',
                  icon: Icons.table_chart,
                  outlined: true,
                  height: 56,
                  onPressed: hasTrees ? () => _run(context, () => shareProjectFile(p, 'csv')) : null,
                ),
                const SizedBox(height: 8),
                BigButton(
                  label: 'خروجی KML',
                  icon: Icons.public,
                  outlined: true,
                  height: 56,
                  onPressed: p.corners.length >= 3
                      ? () => _run(context, () => shareProjectFile(p, 'kml'))
                      : null,
                ),
                const SizedBox(height: 8),
                BigButton(
                  label: 'پشتیبان JSON',
                  icon: Icons.backup,
                  outlined: true,
                  color: kDarkGreen,
                  height: 56,
                  onPressed: () => _run(context, () => shareProjectFile(p, 'json')),
                ),
                const SizedBox(height: 6),
                const Text(
                    'برای بازیابی: صفحه اصلی ← پروژه‌های ذخیره‌شده ← بازیابی از فایل پشتیبان.',
                    style: TextStyle(fontSize: 12.5, color: Colors.black54)),
              ],
            ),
          ),
        );
      },
    );
  }
}
