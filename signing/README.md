# مشخصات کلید امضای نسخهٔ انتشار (Release Signing)

این پوشه کلید امضای نسخهٔ اندروید بازی «دفاع از قلعه» (برند روویا) را نگه می‌دارد.

| مورد | مقدار |
| --- | --- |
| فایل کلید | `signing/rooyaa-release.keystore` |
| نوع مخزن | PKCS12 |
| نام مستعار (alias) | `rooyaa` |
| الگوریتم کلید | RSA 2048 |
| الگوریتم امضا | SHA256withRSA |
| اعتبار | ۱۰۰۰۰ روز |
| صاحب گواهی (DN) | `CN=Rooyaa, OU=Rooyaa Games, O=Rooyaa, L=Tehran, C=IR` |
| اثر انگشت SHA-256 گواهی | `F4:F4:49:32:B9:4F:AE:0E:07:12:B9:1A:7E:D6:68:79:3F:DB:F5:04:F2:86:14:BD:EA:21:1F:92:52:73:1E:00` |
| رمز مخزن و رمز کلید | در فایل `signing/keystore.properties` (همین پوشه) |

> **نکتهٔ امنیتی:** رمزها عمداً در chat نوشته نشده‌اند و فقط در فایل
> `signing/keystore.properties` هستند. اگر این مخزن عمومی است، بهتر است بعد از
> اولین انتشار، رمزها را به Secrets مخزن منتقل کنید و فایل رمز را از مخزن بردارید.
> اگر این کلید گم شود، دیگر نمی‌توانید نسخه‌های بعدی را با همان امضا منتشر کنید.

## ساخت دوبارهٔ APK

```bash
export JAVA_HOME=/path/to/jdk17
export ANDROID_HOME=/path/to/android-sdk
source <(grep -E "^(storePassword|keyPassword)=" signing/keystore.properties | sed 's/^storePassword=/export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=/;s/^keyPassword=.*//')
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$PWD/signing/rooyaa-release.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="rooyaa"
godot --headless --path . --import
godot --headless --path . --export-release "Android" build/rooyaa-castle-defense-1.0.0.apk
```

## بررسی امضا

```bash
apksigner verify --verbose --print-certs build/rooyaa-castle-defense-1.0.0.apk
```
