import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/util.dart';
import 'orchard_map.dart';

/// دکمه بزرگ مناسب کار در فضای باز و زیر نور آفتاب.
class BigButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final bool outlined;
  final double height;

  const BigButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color,
    this.outlined = false,
    this.height = 64,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? kGreen;
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 26),
        const SizedBox(width: 10),
        Flexible(
          child: Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
      ],
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    return SizedBox(
      height: height,
      width: double.infinity,
      child: outlined
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: c,
                side: BorderSide(color: c, width: 2),
                shape: shape,
              ),
              child: child,
            )
          : ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: c,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.black12,
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}

void snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirmDialog(BuildContext context, String title, String body,
    {String yes = 'بله', String no = 'انصراف'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
      ],
    ),
  );
  return r == true;
}

Future<String?> askText(BuildContext context, String title,
    {String initial = '', String hint = ''}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctl,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
        style: const TextStyle(fontSize: 18),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('تأیید')),
      ],
    ),
  );
}

/// برگه اطلاعات یک درخت با امکان تغییر وضعیت.
Future<void> showTreeSheet(
  BuildContext context,
  Project project,
  TreePoint t, {
  void Function(TreePoint t)? onNavigate,
}) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(
                  t.disabled
                      ? Icons.block
                      : (t.planted ? Icons.check_circle : Icons.park_outlined),
                  color: t.disabled ? kRed : (t.planted ? kGreen : kNeutral),
                  size: 30,
                ),
                const SizedBox(width: 8),
                Text('درخت شماره ${fa('${t.seq}')}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 8),
              Text('ردیف ${fa('${t.row}')}، جایگاه ${fa('${t.indexInRow}')} در ردیف',
                  style: const TextStyle(fontSize: 16)),
              Text('وضعیت: ${t.statusFa}', style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 4),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                    '${t.lat.toStringAsFixed(7)}, ${t.lng.toStringAsFixed(7)}',
                    style: const TextStyle(fontSize: 15, color: Colors.black54)),
              ),
              const SizedBox(height: 14),
              if (onNavigate != null && !t.disabled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BigButton(
                    label: 'رفتن به این درخت',
                    icon: Icons.navigation,
                    color: kBlue,
                    height: 54,
                    onPressed: () {
                      Navigator.pop(ctx);
                      onNavigate(t);
                    },
                  ),
                ),
              if (!t.disabled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BigButton(
                    label: t.planted ? 'لغو ثبت کاشت' : 'ثبت کاشت (دستی)',
                    icon: t.planted ? Icons.undo : Icons.check,
                    outlined: true,
                    height: 54,
                    onPressed: () async {
                      t.planted = !t.planted;
                      t.skipped = false;
                      t.plantedAt =
                          t.planted ? DateTime.now().millisecondsSinceEpoch : null;
                      await appState.save(project);
                      setSt(() {});
                    },
                  ),
                ),
              BigButton(
                label: t.disabled ? 'فعال کردن نقطه' : 'غیرفعال کردن نقطه (مانع)',
                icon: t.disabled ? Icons.add_circle_outline : Icons.block,
                color: kRed,
                outlined: true,
                height: 54,
                onPressed: () async {
                  t.disabled = !t.disabled;
                  if (t.disabled) t.planted = false;
                  await appState.save(project);
                  setSt(() {});
                },
              ),
            ],
          ),
        ),
      );
    }),
  );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const StatTile(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      this.color = kGreen});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: color.withAlpha(25),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54)),
                  Text(value,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
