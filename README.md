# باغ‌نشان (BaghNeshan)

اپ اندروید فلاتر برای ثبت مرز زمین با GPS، طراحی محل کاشت درختان و راهنمایی تا هر نقطهٔ کاشت.

## ساختار مخزن

- `lib/` — کد برنامه (Flutter/Dart)
- `test/` — تست‌های واحد (هندسه)
- `assets/beep.wav.gz.b64` — صدای کوتاه رسیدن (wav فشرده‌شده با gzip و base64؛ چون آپلود فایل باینری از طریق کانکتور ممکن نبود)
- `tools/prepare_build.sh` — آماده‌سازی بیلد: `flutter create`، ساخت `assets/beep.wav`، دریافت فونت وزیرمتن، امضای release
- `tools/patch_android.py` — پچ پوشهٔ اندرویدِ تولیدشده: مجوزها، نام نمایشی، `compileSdk 36` و تنظیم امضا
- `.github/workflows/build.yml` — ساخت APK و انتشار آن در Releases

## اجرای محلی

```bash
bash tools/prepare_build.sh   # ساخت پوشهٔ android و آماده‌سازی فونت/صدا
flutter pub get
flutter test
flutter run --release
```

## امضای release (اختیاری)

اگر این Secretها در تنظیمات گیت‌هاب ریپو ثبت شوند، APK با کلید release امضا می‌شود:

| Secret | توضیح |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | خروجی `base64 -w0 release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | رمز کیستور |
| `ANDROID_KEY_ALIAS` | نام alias کلید |
| `ANDROID_KEY_PASSWORD` | رمز کلید |

بدون این Secrets، بیلد همچنان کار می‌کند ولی APK با کلید debug امضا می‌شود و برای گوگل‌پلی مناسب نیست.

## فونت وزیرمتن

فونت‌ها در زمان بیلد از نسخهٔ ثابت `v33.003` (commit `83629f8`) دریافت و SHA-256 آن‌ها بررسی می‌شود. اگر می‌خواهید کاملاً آفلاین باشید، دو فایل `Vazirmatn-Regular.ttf` و `Vazirmatn-Bold.ttf` را در `assets/fonts/` قرار دهید؛ اسکریپت اگر فایل درست موجود باشد دانلود را رد می‌کند.
