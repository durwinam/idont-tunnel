# 🚀 IDONT Tunnel
### تونل امن و هوشمند انتقال ترافیک MTProto با رمزنگاری Noise

<p align="center">
  <b>راهکاری سبک، امن و خودکار برای ایجاد تونل بین سرور ایران و سرور خارجی</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-1.2.1-00bcd4?style=for-the-badge" />
  <img src="https://img.shields.io/badge/Linux-Supported-4caf50?style=for-the-badge&logo=linux" />
  <img src="https://img.shields.io/badge/Engine-Rathole-blue?style=for-the-badge" />
  <img src="https://img.shields.io/badge/Encryption-Noise-purple?style=for-the-badge" />
</p>

---

## ✨ معرفی

**IDONT Tunnel** یک راهکار سبک و امن برای راه‌اندازی تونل انتقال ترافیک MTProto بین سرور ایران و سرور خارجی است.

این پروژه با استفاده از موتور **Rathole** و پروتکل رمزنگاری **Noise**، ارتباطی رمزگذاری‌شده میان دو سرور برقرار می‌کند.

اسکریپت نصب، تنظیمات موردنیاز سمت سرور ایران را به‌صورت خودکار انجام می‌دهد؛ از دریافت باینری گرفته تا ساخت کلیدهای رمزنگاری، تنظیم سرویس systemd، مدیریت پورت‌ها و راه‌اندازی تونل.

این پروژه برای استفاده در کنار **IDONT-PANEL** طراحی شده است.

## 🔥 امکانات

- نصب خودکار و سریع روی سرور لینوکسی
- تونل انتقال ترافیک MTProto
- رمزنگاری ارتباط با Noise
- استفاده از موتور Rathole
- ساخت خودکار کلید خصوصی و عمومی
- تولید لینک اختصاصی اتصال به پنل
- پشتیبانی از چندین Forward Port
- انتخاب خودکار پورت تونل در زمان نصب
- تشخیص پورت‌های اشغال‌شده
- تنظیم خودکار فایروال UFW و Firewalld در صورت فعال بودن
- تنظیمات بهینه شبکه و TCP
- پشتیبانی از TCP BBR در صورت وجود
- اجرای دائمی با systemd
- راه‌اندازی مجدد خودکار سرویس در صورت خرابی
- Watchdog برای بررسی و بازیابی سرویس
- ابزار مدیریت اختصاصی با دستور `idont-tunnel`
- نمایش وضعیت سرویس و اتصال Node خارجی
- بررسی سلامت و عیب‌یابی خودکار
- مشاهده لاگ‌های سرویس
- افزودن و حذف پورت‌های Forward بدون نصب مجدد
- به‌روزرسانی موتور Rathole
- به‌روزرسانی خود اسکریپت نصب
- امکان حذف سرویس با حفظ یا پاک‌سازی تنظیمات

## 🧩 معماری پروژه

```text
              ┌─────────────────────┐
              │     IDONT-PANEL     │
              │   Foreign Server    │
              │   Rathole Client    │
              └──────────┬──────────┘
                         │
                         │ Encrypted Noise Tunnel
                         │
              ┌──────────▼──────────┐
              │    Iran Server     │
              │   IDONT Tunnel     │
              │   Rathole Server   │
              └──────────┬──────────┘
                         │
                         │ Forwarded Traffic
                         │
              ┌──────────▼──────────┐
              │    MTProto Proxy   │
              │    Service Port    │
              └─────────────────────┘
```

**نکته:** این اسکریپت برای آماده‌سازی سمت ایران است. بخش خارجی تونل معمولاً توسط IDONT-PANEL مدیریت و نصب می‌شود.

## 📥 نصب سریع

برای نصب روی سرور ایران، با دسترسی Root دستور زیر را اجرا کنید:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh) install
```

اسکریپت مراحل نصب را انجام داده و اطلاعات موردنیاز را از شما دریافت می‌کند.

در پایان نصب، لینک اختصاصی تونل نمایش داده می‌شود.

این لینک را در بخش مدیریت Tunnel داخل IDONT-PANEL وارد کنید.

### نصب بدون پرسش تعاملی

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh) install --yes
```

### نصب با تنظیمات مشخص

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh) install \
  --host YOUR_IRAN_SERVER_IP \
  --tunnel-port 25000 \
  --forward 443 \
  --yes
```

پارامترها:

| پارامتر | توضیح |
|---|---|
| `--host` | IP عمومی یا دامنه سرور ایران |
| `--tunnel-port` | پورت ارتباط تونل |
| `--forward` | پورت سرویس قابل انتقال |
| `--yes` | نصب بدون پرسش تعاملی |
| `--reinstall` | نصب مجدد و تولید کلیدهای جدید |
| `--no-tune` | غیرفعال‌کردن تنظیمات بهینه شبکه |
| `--no-watchdog` | غیرفعال‌کردن Watchdog |

## 🖥️ سیستم‌عامل و پیش‌نیازها

- سیستم‌عامل لینوکس
- دسترسی Root یا اجرای دستورات با سطح دسترسی مدیریتی
- systemd برای مدیریت خودکار سرویس
- اتصال اینترنت برای دریافت Rathole
- معماری پردازنده:
  - `x86_64`
  - `aarch64`

در صورت نبود ابزارهای `curl` و `unzip`، اسکریپت در توزیع‌های پشتیبانی‌شده به‌صورت خودکار آن‌ها را نصب می‌کند.

## ⚙️ مدیریت تونل

پس از نصب، ابزار مدیریت اختصاصی در دسترس خواهد بود.

### مشاهده وضعیت

```bash
idont-tunnel status
```

### بررسی سلامت تونل

```bash
idont-tunnel doctor
```

### نمایش لینک اتصال

```bash
idont-tunnel link
```

### مشاهده لاگ‌ها

```bash
idont-tunnel logs
```

### مشاهده زنده لاگ‌ها

```bash
idont-tunnel logs -f
```

### راه‌اندازی مجدد سرویس

```bash
idont-tunnel restart
```

### افزودن Forward Port

```bash
idont-tunnel add-forward 8443
```

یا با نام اختصاصی:

```bash
idont-tunnel add-forward 8443:mtproto
```

### حذف Forward Port

```bash
idont-tunnel remove-forward 8443
```

### به‌روزرسانی موتور Rathole

```bash
idont-tunnel update
```

### به‌روزرسانی اسکریپت

```bash
idont-tunnel self-update
```

### منوی مدیریت تعاملی

```bash
idont-tunnel menu
```

### حذف تونل

```bash
idont-tunnel uninstall
```

برای حذف کامل تنظیمات:

```bash
idont-tunnel uninstall --purge
```

## 🔐 امنیت

- ارتباط بین دو سرور با Noise رمزنگاری می‌شود.
- کلیدهای رمزنگاری به‌صورت خودکار تولید می‌شوند.
- فایل‌های حساس تنظیمات با سطح دسترسی محدود ذخیره می‌شوند.
- سرویس با کاربر سیستمی اختصاصی اجرا می‌شود.
- لینک اتصال شامل اطلاعات حساس است.

**لینک تونل را در اختیار افراد غیرمجاز قرار ندهید.**

## 🛠️ عیب‌یابی

اگر تونل برقرار نشد، ابتدا دستور زیر را اجرا کنید:

```bash
idont-tunnel doctor
```

سپس وضعیت سرویس را بررسی کنید:

```bash
idont-tunnel status
```

برای مشاهده خطاهای سرویس:

```bash
journalctl -u idont-tunnel -n 100 --no-pager
```

موارد زیر را بررسی کنید:

- پورت تونل در فایروال سرور باز باشد.
- فایروال ارائه‌دهنده VPS مانع ارتباط نشده باشد.
- IP یا دامنه سرور ایران صحیح باشد.
- Node خارجی در IDONT-PANEL به لینک تونل متصل شده باشد.
- پورت سرویس MTProto روی سرور مقصد فعال باشد.

## 📦 مخزن پروژه

GitHub:

https://github.com/durwinam/idont-tunnel

## 👨‍💻 توسعه‌دهنده

**IDONT Tunnel — Developed by Durwinam**

