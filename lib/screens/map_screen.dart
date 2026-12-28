import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/gps.dart';
import '../core/models.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';
import 'navigation_screen.dart';

/// نقشه شماتیک باغ (کاملاً آفلاین).
class MapScreen extends StatefulWidget {
  final Project project;
  const MapScreen({super.key, required this.project});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final GpsTracker tracker = GpsTracker();
  bool gpsOn = false;

  Project get p => widget.project;

  @override
  void dispose() {
    tracker.dispose();
    super.dispose();
  }

  Future<void> _toggleGps() async {
    if (gpsOn) {
      await tracker.stop();
      setState(() => gpsOn = false);
      return;
    }
    setState(() => gpsOn = true);
    await tracker.start();
    if (mounted && tracker.status != GpsStatus.ok) {
      snack(context, gpsStatusMessage(tracker.status));
      setState(() => gpsOn = false);
    }
  }

  void _openNav(int? seq) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => NavigationScreen(project: p, initialTargetId: seq)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, tracker]),
      builder: (context, _) {
        final target = p.treeById(p.currentTargetId) ?? p.nextTarget(0);
        return Scaffold(
          appBar: AppBar(
            title: Text(p.name),
            actions: [
              IconButton(
                tooltip: gpsOn ? 'خاموش‌کردن نمایش موقعیت' : 'نمایش موقعیت من',
                icon: Icon(gpsOn ? Icons.gps_fixed : Icons.gps_not_fixed),
                onPressed: _toggleGps,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'کاشته‌شده ${fa('${p.plantedCount}')} از ${fa('${p.totalPoints}')} (${fa(p.percent.toStringAsFixed(0))}٪)',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: p.totalPoints == 0 ? 0 : p.plantedCount / p.totalPoints,
                        minHeight: 8,
                        color: kGreen,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: OrchardMap(
                    project: p,
                    user: gpsOn ? tracker.last : null,
                    targetId: target?.seq,
                    onTreeTap: (t) =>
                        showTreeSheet(context, p, t, onNavigate: (t) => _openNav(t.seq)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: BigButton(
                    label: 'راهنمای کاشت (ناوبری)',
                    icon: Icons.navigation,
                    color: kBlue,
                    onPressed: () => _openNav(null),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
