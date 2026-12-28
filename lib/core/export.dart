import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';
import 'util.dart';

String projectCsv(Project p) {
  final b = StringBuffer('﻿');
  b.writeln('tree_number,row_number,tree_in_row,latitude,longitude,status');
  for (final t in p.trees) {
    b.writeln(
        '${t.seq},${t.row},${t.indexInRow},${t.lat.toStringAsFixed(8)},${t.lng.toStringAsFixed(8)},${t.statusKey}');
  }
  return b.toString();
}

String _xml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String projectKml(Project p) {
  final b = StringBuffer();
  b.writeln('<?xml version="1.0" encoding="UTF-8"?>');
  b.writeln('<kml xmlns="http://www.opengis.net/kml/2.2"><Document>');
  b.writeln('<name>${_xml(p.name)}</name>');
  if (p.corners.length >= 3) {
    b.writeln('<Placemark><name>مرز زمین</name><Polygon><outerBoundaryIs><LinearRing><coordinates>');
    for (final c in [...p.corners, p.corners.first]) {
      b.writeln('${c.lng.toStringAsFixed(8)},${c.lat.toStringAsFixed(8)},0');
    }
    b.writeln('</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>');
  }
  for (final t in p.trees) {
    b.writeln('<Placemark><name>درخت ${t.seq}</name>'
        '<description>ردیف ${t.row} - ${t.statusFa}</description>'
        '<Point><coordinates>${t.lng.toStringAsFixed(8)},${t.lat.toStringAsFixed(8)},0</coordinates></Point></Placemark>');
  }
  b.writeln('</Document></kml>');
  return b.toString();
}

String projectJson(Project p) =>
    const JsonEncoder.withIndent('  ').convert(p.toJson());

String projectSummaryText(Project p) {
  final b = StringBuffer();
  b.writeln('گزارش باغ‌نشان: ${p.name}');
  b.writeln('مساحت زمین: ${formatArea(p.area)}');
  b.writeln('محیط: ${fa(p.perimeter.toStringAsFixed(0))} متر');
  b.writeln(
      'فاصله ردیف‌ها: ${fa(fmtNum(p.settings.rowSpacing))} متر، فاصله درخت‌ها: ${fa(fmtNum(p.settings.treeSpacing))} متر');
  b.writeln('کل نقاط کاشت: ${fa('${p.totalPoints}')}');
  b.writeln('کاشته‌شده: ${fa('${p.plantedCount}')}');
  b.writeln('باقی‌مانده: ${fa('${p.remainingCount}')}');
  b.writeln('پیشرفت: ${fa(p.percent.toStringAsFixed(1))}٪');
  return b.toString();
}

String _safeName(String s) {
  final t = s.replaceAll(RegExp(r'[^\w؀-ۿ]+'), '_');
  return t.isEmpty ? 'project' : t;
}

Future<void> shareProjectFile(Project p, String kind) async {
  late String content;
  late String ext;
  switch (kind) {
    case 'csv':
      content = projectCsv(p);
      ext = 'csv';
      break;
    case 'kml':
      content = projectKml(p);
      ext = 'kml';
      break;
    default:
      content = projectJson(p);
      ext = 'json';
  }
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/baghneshan_${p.id}.$ext');
  await file.writeAsString(content, flush: true);
  await Share.shareXFiles([XFile(file.path)], text: 'باغ‌نشان - ${p.name}');
}

Future<void> shareSummary(Project p) async {
  await Share.share(projectSummaryText(p), subject: 'گزارش ${p.name}');
}
