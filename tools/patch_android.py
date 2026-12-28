#!/usr/bin/env python3
"""پس از `flutter create`، پروژهٔ اندروید تولیدشده را آمادهٔ ساخت می‌کند:
- افزودن مجوزها و نام نمایشی به AndroidManifest.xml
- ثابت‌کردن compileSdk روی ۳۶ در ماژول app
- تنظیم امضای release از روی android/key.properties (در صورت وجود)
هیچ هکِ reflection روی پلاگین‌ها انجام نمی‌شود.
"""
import re
import sys
from pathlib import Path

# ---------------------------------------------------------------- manifest
manifest = Path("android/app/src/main/AndroidManifest.xml")
if not manifest.exists():
    sys.exit("AndroidManifest.xml پیدا نشد؛ ابتدا flutter create اجرا شود.")

text = manifest.read_text(encoding="utf-8")

perms = [
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.VIBRATE",
    "android.permission.WAKE_LOCK",
]
add = ""
for p in perms:
    if p not in text:
        add += f'    <uses-permission android:name="{p}"/>\n'
if add:
    text = text.replace("<application", add + "    <application", 1)

text = re.sub(r'android:label="[^"]*"', 'android:label="باغ‌نشان"', text, count=1)
manifest.write_text(text, encoding="utf-8")
print("AndroidManifest.xml به‌روز شد.")

# ---------------------------------------------------------------- gradle
KTS_SIGNING = '''    // BaghNeshan: release signing from android/key.properties (created from CI secrets)
    val bnKeyPropsFile = rootProject.file("key.properties")
    val bnKeyProps = Properties()
    if (bnKeyPropsFile.exists()) {
        bnKeyPropsFile.inputStream().use { bnKeyProps.load(it) }
    }
    signingConfigs {
        if (bnKeyPropsFile.exists()) {
            create("release") {
                keyAlias = bnKeyProps.getProperty("keyAlias")
                keyPassword = bnKeyProps.getProperty("keyPassword")
                storeFile = file(bnKeyProps.getProperty("storeFile"))
                storePassword = bnKeyProps.getProperty("storePassword")
            }
        }
    }
'''

KTS_SIGNING_USE = '''// BaghNeshan: use release key when configured, otherwise debug (documented fallback)
            signingConfig = if (bnKeyPropsFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")'''

GROOVY_SIGNING = '''    // BaghNeshan: release signing from android/key.properties (created from CI secrets)
    def bnKeyPropsFile = rootProject.file("key.properties")
    def bnKeyProps = new Properties()
    if (bnKeyPropsFile.exists()) {
        bnKeyPropsFile.withInputStream { bnKeyProps.load(it) }
    }
    signingConfigs {
        if (bnKeyPropsFile.exists()) {
            release {
                keyAlias bnKeyProps['keyAlias']
                keyPassword bnKeyProps['keyPassword']
                storeFile file(bnKeyProps['storeFile'])
                storePassword bnKeyProps['storePassword']
            }
        }
    }
'''

GROOVY_SIGNING_USE = '''// BaghNeshan: use release key when configured, otherwise debug (documented fallback)
            signingConfig bnKeyPropsFile.exists() ? signingConfigs.release : signingConfigs.debug'''


def patch_gradle(path: Path, kts: bool) -> None:
    t = path.read_text(encoding="utf-8")
    changed = False

    # import لازم برای Properties (بدون import، نام java در اسکریپت به افزونهٔ java گریدل اشاره می‌کند)
    if kts and "import java.util.Properties" not in t:
        t = "import java.util.Properties\n\n" + t
        changed = True

    # compileSdk: در ماژول app صریحاً حداقل ۳۶
    if "BaghNeshan: compileSdk" not in t:
        m = re.search(r"(?m)^([ \t]*)compileSdk\s*=.*$|^([ \t]*)compileSdkVersion\s+.*$", t)
        if m:
            indent = m.group(1) or m.group(2)
            replacement = f"{indent}// BaghNeshan: compileSdk\n{indent}compileSdk = maxOf(36, flutter.compileSdkVersion)"
            t = t[: m.start()] + replacement + t[m.end():]
            changed = True
        else:
            print("هشدار: خط compileSdk در app/build.gradle پیدا نشد.")

    # امضای release
    if "BaghNeshan: release signing" not in t:
        m = re.search(r"(?m)^([ \t]*)buildTypes\s*\{", t)
        if m:
            block = KTS_SIGNING if kts else GROOVY_SIGNING
            t = t[: m.start()] + block + "\n" + t[m.start():]
            changed = True
        else:
            print("هشدار: بلوک buildTypes پیدا نشد.")

    if "BaghNeshan: use release key" not in t:
        old_kts = 'signingConfig = signingConfigs.getByName("debug")'
        old_groovy = re.compile(r"signingConfig\s+signingConfigs\.debug")
        if kts and old_kts in t:
            t = t.replace(old_kts, KTS_SIGNING_USE, 1)
            changed = True
        elif (not kts) and old_groovy.search(t):
            t = old_groovy.sub(GROOVY_SIGNING_USE, t, count=1)
            changed = True
        else:
            print("هشدار: خط signingConfig پیش‌فرض debug پیدا نشد.")

    if changed:
        path.write_text(t, encoding="utf-8")
        print(f"{path} به‌روز شد.")
    else:
        print(f"{path}: تغییری لازم نبود.")


kts_path = Path("android/app/build.gradle.kts")
groovy_path = Path("android/app/build.gradle")
if kts_path.exists():
    patch_gradle(kts_path, kts=True)
elif groovy_path.exists():
    patch_gradle(groovy_path, kts=False)
else:
    sys.exit("فایل build.gradle ماژول app پیدا نشد.")
