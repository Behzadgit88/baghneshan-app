/// تبدیل ارقام لاتین به فارسی برای نمایش.
String fa(String s) {
  const en = '0123456789';
  const faD = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = en.indexOf(ch);
    if (i >= 0) {
      b.write(faD[i]);
    } else if (ch == '.') {
      b.write('٫');
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

/// عدد را از ورودی کاربر می‌خواند (ارقام فارسی و عربی و ویرگول هم پذیرفته می‌شود).
double? parseNum(String s) {
  const faD = '۰۱۲۳۴۵۶۷۸۹';
  const arD = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final ch in s.trim().split('')) {
    final i1 = faD.indexOf(ch);
    final i2 = arD.indexOf(ch);
    if (i1 >= 0) {
      b.write(i1);
    } else if (i2 >= 0) {
      b.write(i2);
    } else if (ch == '٫' || ch == ',' || ch == '،') {
      b.write('.');
    } else {
      b.write(ch);
    }
  }
  return double.tryParse(b.toString());
}

/// عدد بدون صفرهای اضافی (۵.۰ → ۵).
String fmtNum(double v) {
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  return v.toStringAsFixed(1);
}

/// مساحت به متر مربع و هکتار.
String formatArea(double m2) {
  final ha = m2 / 10000;
  return '${fa(m2.toStringAsFixed(0))} متر مربع (${fa(ha.toStringAsFixed(2))} هکتار)';
}

String formatMeters(double m) {
  if (m >= 1000) return '${fa((m / 1000).toStringAsFixed(2))} کیلومتر';
  return '${fa(m.toStringAsFixed(m < 10 ? 1 : 0))} متر';
}
