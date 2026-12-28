import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/export.dart';
import '../core/util.dart';
import '../widgets/common.dart';
import '../widgets/orchard_map.dart';

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  Future<void> _restore(BuildContext context) async {
    try {
      final r = await FilePicker.platform.pickFiles(withData: true);
      if (r == null || r.files.isEmpty) return;
      final f = r.files.single;
      final bytes = f.bytes ?? await File(f.path!).readAsBytes();
      final p = await appState.importJson(utf8.decode(bytes));
      if (context.mounted) snack(context, 'پروژه «${p.name}» بازیابی شد.');
    } on FormatException catch (e) {
      if (context.mounted) snack(context, e.message);
    } catch (_) {
      if (context.mounted) {
        snack(context, 'بازیابی انجام نشد. فایل پشتیبان معتبر باغ‌نشان را انتخاب کنید.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final list = appState.projects;
        return Scaffold(
          appBar: AppBar(title: const Text('پروژه‌های ذخیره‌شده')),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('هنوز پروژه‌ای ندارید.\nاز صفحه اصلی «پروژه جدید» را بزنید.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 16)),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: list.length,
                          itemBuilder: (ctx, i) {
                            final p = list[i];
                            final isCur = appState.current?.id == p.id;
                            return Card(
                              child: ListTile(
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                leading: Icon(isCur ? Icons.check_circle : Icons.park,
                                    color: isCur ? kGreen : kNeutral, size: 32),
                                title: Text(p.name,
                                    style: const TextStyle(
                                        fontSize: 18, fontWeight: FontWeight.w700)),
                                subtitle: Text(p.layoutAccepted
                                    ? '${fa('${p.plantedCount}')} از ${fa('${p.totalPoints}')} درخت کاشته شده'
                                    : (p.boundaryDone
                                        ? 'مرز ثبت شده، محل کاشت طراحی نشده'
                                        : 'مرز ثبت نشده')),
                                onTap: () async {
                                  await appState.select(p);
                                  if (context.mounted) Navigator.pop(context);
                                },
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'rename') {
                                      final n = await askText(context, 'نام جدید', initial: p.name);
                                      if (n != null) await appState.rename(p, n);
                                    } else if (v == 'backup') {
                                      await shareProjectFile(p, 'json');
                                    } else if (v == 'delete') {
                                      final ok = await confirmDialog(context, 'حذف پروژه',
                                          'پروژه «${p.name}» و همه اطلاعاتش برای همیشه حذف می‌شود. ادامه می‌دهید؟',
                                          yes: 'حذف');
                                      if (ok) await appState.deleteProject(p);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'rename', child: Text('تغییر نام')),
                                    PopupMenuItem(value: 'backup', child: Text('پشتیبان‌گیری (JSON)')),
                                    PopupMenuItem(value: 'delete', child: Text('حذف')),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: BigButton(
                    label: 'بازیابی از فایل پشتیبان',
                    icon: Icons.upload_file,
                    outlined: true,
                    onPressed: () => _restore(context),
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
