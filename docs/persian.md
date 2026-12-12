# پیش‌نمایش فارسی

اگر نوشته‌ها در گوشی وارونه دیده می‌شوند، نسخهٔ جدید را بگیرید و دستور زیر را اجرا کنید. در این حالت، متن فارسی به ترتیب طبیعی به پایانه فرستاده می‌شود و نمایش راست‌به‌چپ را برنامهٔ اتصال شما انجام می‌دهد.

```bash
bash sentinel.sh --persian-preview
```

با کلیدهای بالا و پایین یا کلیدهای J و K در فهرست حرکت کنید. با کلید Enter جزئیات را ببینید و با همان کلید برگردید. برای خروج کلید Q را بزنید.

عنوان صفحه باید «مدیریت سرور» و گزینهٔ چهارم «راه‌اندازی گام‌به‌گام» باشد. اگر حروف جدا یا وارونه دیده می‌شوند، حالت دوم را امتحان کنید.

```bash
bash sentinel.sh --persian-whiptail
```

این دو حالت فقط برای بررسی نمایش فارسی هستند. هیچ بسته‌ای نصب نمی‌کنند و تنظیمات سرور را تغییر نمی‌دهند. مراحل اجرایی و پیام‌های تأیید همچنان انگلیسی هستند.

## Choose a display mode

The native preview introduced in v0.7.0 was confirmed readable on one Android phone over SSH. Other clients and fonts can render differently.

- **Native** (`--persian-preview`) sends each label as one uninterrupted UTF-8 string in logical order. The terminal handles direction and shaping. Navigation hints and the selection counter stay on a separate line.
- **Whiptail** (`--persian-whiptail`) is an alternative for terminals without native shaping. Some builds reorder the text before sending it. A client applying a second pass may reverse the letters. This mode falls back to native display if Whiptail or a UTF-8 locale is missing.
- Both modes use plain text for piped output or terminals smaller than 36 columns by 14 rows. The preview has no administrative actions. Select item 11 or 12 for sample details.

Choose the font in your local SSH client if supported. [Vazir Code](https://github.com/rastikerdar/vazir-code-font) is a monospaced option from an archived project. [Vazirmatn](https://github.com/rastikerdar/vazirmatn) works well in browser layouts. Changing the server font cannot select a remote client's typeface.

Thanks to Saber Rastikerdar and the font contributors. Sentinel bundles no fonts.
