# پیش‌نمایش فارسی

برای بررسی نمایش حروف فارسی در پایانه، دستور زیر را اجرا کنید. این پیش‌نمایش هیچ بسته‌ای نصب نمی‌کند و تنظیمات سرور را تغییر نمی‌دهد.

```bash
bash sentinel.sh --persian-preview
```

قلم را در برنامه‌ای انتخاب کنید که با آن به سرور وصل می‌شوید. برای پایانهٔ متنی، «وزیر کد» را امتحان کنید. اگر حروف جدا یا وارونه دیده می‌شوند، نمایش متن راست‌به‌چپ و اتصال حروف را در برنامه بررسی کنید. برای خروج از فهرست، «بازگشت» را انتخاب کنید.

این نسخه فقط نمونهٔ نمایش فارسی است. مراحل اجرایی و پیام‌های تأیید همچنان انگلیسی هستند.

## Test your terminal

The preview displays sample menu labels. Selecting **11** shows the network labels. No entry runs an administrative action. Whiptail opens in a UTF-8 terminal with at least 36 columns and 14 rows when already installed. Otherwise the preview prints plain text. Pipe the output through `cat` to compare plain text with the dialog.

1. Choose a font on the computer or phone running your SSH client. [Vazir Code](https://github.com/rastikerdar/vazir-code-font) is a monospaced option from an archived project. [Vazirmatn](https://github.com/rastikerdar/vazirmatn) works well in browser layouts and clients that support proportional fallback.
2. Check that the top item reads **مشخصات سرور** with connected letters, the item numbers stay in order and the borders align.
3. If one mode displays incorrectly, compare another terminal profile. Some Whiptail builds already shape and reorder Persian text. A second pass by the client can reverse it again. Installing a font on the VPS cannot select the font in a remote SSH client.

Thanks to Saber Rastikerdar and the font contributors. The standalone script contains no bundled fonts.
