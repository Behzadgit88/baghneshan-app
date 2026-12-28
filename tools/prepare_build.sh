#!/usr/bin/env bash
# آماده‌سازی پروژه برای ساخت:
#   1) ساخت اسکلت اندروید با flutter create
#   2) بازسازی assets/beep.wav از نسخهٔ فشرده‌شدهٔ gzip+base64 موجود در مخزن
#   3) دریافت فونت وزیرمتن از نسخهٔ ثابت (commit مشخص) با بررسی SHA-256
#   4) آماده‌سازی امضای release در صورت وجود Secrets
#   5) پچ AndroidManifest و فایل‌های Gradle با tools/patch_android.py
set -euo pipefail

flutter create --platforms=android --org com.baghneshan --project-name baghneshan .
rm -f test/widget_test.dart

# --- صدای کوتاه: فایل اصلی باینری است؛ نسخهٔ gzip+base64 در مخزن نگه داشته شده ---
if [ -f assets/beep.wav.gz.b64 ]; then
  base64 -d assets/beep.wav.gz.b64 | gzip -dc > assets/beep.wav
fi

# --- فونت وزیرمتن: نسخهٔ ثابت v33.003 به‌جای شاخهٔ متحرک master ---
VAZIR_COMMIT="83629f877e8f084cc07b47030b5d3a0ff06c76ec"
FONT_BASE="https://raw.githubusercontent.com/rastikerdar/vazirmatn/${VAZIR_COMMIT}/fonts/ttf"
mkdir -p assets/fonts

verify_font() {
  local name="$1" sha="$2"
  local dest="assets/fonts/${name}"
  if [ -s "$dest" ] && printf '%s  %s\n' "$sha" "$dest" | sha256sum -c --status; then
    return 0
  fi
  curl -fsSL --retry 3 -o "${dest}.tmp" "${FONT_BASE}/${name}"
  if ! printf '%s  %s\n' "$sha" "${dest}.tmp" | sha256sum -c --status; then
    echo "خطا: SHA-256 فونت ${name} مطابقت ندارد." >&2
    rm -f "${dest}.tmp"
    exit 1
  fi
  mv "${dest}.tmp" "$dest"
}

verify_font Vazirmatn-Regular.ttf b69fd4c680b8f3f225feabcc655a2c585d97627b8f5f5c0f9985e894069f3a56
verify_font Vazirmatn-Bold.ttf f635fdbea28f265de395ba83b4b1570dcf2f58d13c65469e61903b1c2d2ae723

# --- امضای release از روی Secrets (اختیاری) ---
if [ -n "${KEYSTORE_BASE64:-}" ]; then
  if [ -z "${KEYSTORE_PASSWORD:-}" ] || [ -z "${KEY_ALIAS:-}" ] || [ -z "${KEY_PASSWORD:-}" ]; then
    echo "خطا: ANDROID_KEYSTORE_BASE64 تنظیم شده ولی ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS / ANDROID_KEY_PASSWORD کامل نیست." >&2
    exit 1
  fi
  printf '%s' "$KEYSTORE_BASE64" | base64 -d > android/app/release-keystore.jks
  chmod 600 android/app/release-keystore.jks
  cat > android/key.properties <<EOF
storeFile=release-keystore.jks
storePassword=${KEYSTORE_PASSWORD}
keyAlias=${KEY_ALIAS}
keyPassword=${KEY_PASSWORD}
EOF
  chmod 600 android/key.properties
  echo "امضای release فعال است."
else
  echo "هشدار: ANDROID_KEYSTORE_BASE64 تنظیم نشده؛ APK با کلید debug امضا می‌شود و برای انتشار در گوگل‌پلی مناسب نیست."
fi

python3 tools/patch_android.py
