import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';
import 'boundary_screen.dart';
import 'map_screen.dart';
import 'navigation_screen.dart';
import 'projects_screen.dart';
import 'report_screen.dart';
import 'spacing_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Project? _need(BuildContext c, {bool boundary = false, bool trees = false}) {
    final p = appState.current;
    if (p == null) {
      snack(c, 'ابتدا یک پروژه بسازید یا از «پروژه‌های ذخیره‌شده» انتخاب کنید.');
      return null;
    }
    if ((boundary || trees) && !p.boundaryDone) {
      snack(c, 'ابتدا مرز زمین را ثبت و ذخیره کنید.');
      return null;
    }
    if (trees && !p.layoutAccepted) {
      snack(c, 'ابتدا محل کاشت را طراحی و تأیید کنید.');
      return null;
    }
    return p;
  }

  void _go(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

  String _nextStep(Project? p) {
    if (p == null) return 'گام بعدی: یک پروژه جدید بسازید.';
    if (!p.boundaryDone) return 'گام بعدی: دور زمین بگردید و گوشه‌ها را ثبت کنید.';
    if (!p.layoutAccepted) return 'گام بعدی: فاصله کاشت را تنظیم و نقاط را تولید کنید.';
    if (p.remainingCount > 0) return 'گام بعدی: با «راهنمای کاشت» به سراغ درخت بعدی بروید.';
    return 'همه درخت‌ها کاشته شدند. آفرین!';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final p = appState.current;
        return Scaffold(
          appBar: AppBar(title: const Text('باغ‌نشان')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  elevation: 0,
                  color: kGreen.withAlpha(30),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const Icon(Icons.park, color: kGreen, size: 34),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p == null ? 'پروژه‌ای انتخاب نشده' : p.name,
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ]),
                        if (p != null && p.boundaryDone) ...[
                          const SizedBox(height: 8),
                          Text('مساحت: ${formatArea(p.area)}'),
                        ],
                        if (p != null && p.layoutAccepted) ...[
                          Text(
                              'کاشته‌شده: ${fa('${p.plantedCount}')} از ${fa('${p.totalPoints}')} (${fa(p.percent.toStringAsFixed(0))}٪)'),
                        ],
                        const SizedBox(height: 8),
                        Text(_nextStep(p),
                            style: const TextStyle(color: kDarkGreen, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                BigButton(
                  label: 'پروژه جدید',
                  icon: Icons.add_circle,
                  onPressed: () async {
                    final name = await askText(context, 'نام باغ یا پروژه',
                        hint: 'مثلاً باغ پشت خانه');
                    if (name == null) return;
                    await appState.createProject(name);
                    if (context.mounted) {
                      snack(context, 'پروژه ساخته شد. حالا مرز زمین را ثبت کنید.');
                    }
                  },
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'پروژه‌های ذخیره‌شده',
                  icon: Icons.folder_open,
                  color: kDarkGreen,
                  onPressed: () => _go(context, const ProjectsScreen()),
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'ثبت مرز زمین',
                  icon: Icons.edit_location_alt,
                  onPressed: () {
                    final pr = _need(context);
                    if (pr != null) _go(context, BoundaryScreen(project: pr));
                  },
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'طراحی محل کاشت',
                  icon: Icons.grid_on,
                  onPressed: () {
                    final pr = _need(context, boundary: true);
                    if (pr != null) _go(context, SpacingScreen(project: pr));
                  },
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'نقشه باغ',
                  icon: Icons.map,
                  onPressed: () {
                    final pr = _need(context, trees: true);
                    if (pr != null) _go(context, MapScreen(project: pr));
                  },
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'راهنمای کاشت',
                  icon: Icons.navigation,
                  color: kBlue,
                  onPressed: () {
                    final pr = _need(context, trees: true);
                    if (pr != null) _go(context, NavigationScreen(project: pr));
                  },
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'گزارش پیشرفت',
                  icon: Icons.bar_chart,
                  color: kDarkGreen,
                  onPressed: () {
                    final pr = _need(context);
                    if (pr != null) _go(context, ReportScreen(project: pr));
                  },
                ),
                const SizedBox(height: 16),
                const Text(
                  'توجه: دقت GPS گوشی معمولاً چند متر است و بسته به آسمان باز، ابر و ساختمان‌ها تغییر می‌کند. '
                  'دقت سانتی‌متری از GPS معمولی گوشی انتظار نداشته باشید.',
                  style: TextStyle(fontSize: 12.5, color: Colors.black54),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
