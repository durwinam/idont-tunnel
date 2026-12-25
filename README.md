<div dir="rtl" align="center">

<img src="assets/logo.png" width="150" alt="IDONT Tunnel">

# IDONT Tunnel

**تانل اختصاصی پروکسی MTProto برای سرور ایران**
سریع · رمزنگاری‌شده · بدون داکر · نصب با یک خط

![version](https://img.shields.io/badge/version-1.2.1-8b5cf6?style=for-the-badge)
![platform](https://img.shields.io/badge/linux-systemd-22d3ee?style=for-the-badge)
![docker](https://img.shields.io/badge/docker-not%20needed-34d399?style=for-the-badge)
![engine](https://img.shields.io/badge/engine-rathole%20%2B%20Noise-f472b6?style=for-the-badge)

</div>

<div dir="rtl">

## ✨ این پروژه چیست؟

IDONT Tunnel بخش **سرور ایران** تانل پنل [IDONT-PANEL](https://github.com/durwinam) است. ترافیک کاربران از طریق پورت فوروارد روی سرور ایران وارد می‌شود، داخل یک تانل رمزنگاری‌شده به سرور خارج می‌رسد و از آنجا به تلگرام می‌رود. **فقط برای پروکسی MTProto** ساخته شده و کار دیگری نمی‌کند.

سمت **سرور خارج را خود پنل ایدونت خودکار نصب می‌کند**؛ شما فقط روی سرور ایران همین اسکریپت را اجرا می‌کنید و لینک تانل را در پنل وارد می‌کنید.

## 🚀 نصب (یک خط)

روی سرور ایران، با دسترسی root:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh) install
```

اسکریپت این چیزها را می‌پرسد:

| سؤال | توضیح |
|---|---|
| آی‌پی یا دامنه‌ی سرور ایران | آدرسی که کاربران و سرور خارج به آن وصل می‌شوند |
| **پورت تانل** | سرور خارج برای برقراری تانل به این پورت وصل می‌شود |
| **پورت فوروارد** | پورتی که کاربر در لینک پروکسی می‌بیند (مثلاً `443`) |
| تنظیم شبکه برای سرعت؟ | BBR، بافرهای بزرگ‌تر و MTU probing (پیش‌فرض: بله، `--no-tune` برای رد کردن) |
| نگهبان خودترمیم‌گر؟ | اگر تانل افتاد، خودش ریستارت می‌کند (پیش‌فرض: بله، `--no-watchdog` برای رد کردن) |

در پایان یک **لینک تانل** (مثل یک سکرت یکتا) می‌دهد؛ آن را در **پنل ← پروکسی ← پروکسی تانل** وارد کنید و تانل برقرار می‌شود.

نصب بدون پرسش (مناسب اسکریپت و اتوماسیون):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh) \
  install --yes --host IRAN_IP_OR_DOMAIN --tunnel-port 24001 --forward 443:mtproxy
```

## 🧭 نحوه‌ی کار

```mermaid
flowchart LR
  U[👤 کاربر] -->|IP یا دامنه‌ی ایران : پورت فوروارد| I[🇮🇷 سرور ایران]
  I ==>|تانل رمزنگاری‌شده Noise : پورت تانل| F[🌍 سرور خارج - نود IDONT]
  F --> T[(Telegram)]
```

- سرور خارج به ایران **وصل می‌شود** (تانل ریورس)، پس نیازی نیست ایران به خارج دسترسی مستقیم داشته باشد.
- پورت فوروارد فقط وقتی باز می‌شود که سرور خارج با موفقیت وارد تانل شده باشد.
- هر پروکسی می‌تواند پورت فوروارد جدای خودش را داشته باشد، همه از یک تانل رد می‌شوند.
- پروکسی را همچنان می‌توانید **مستقیم و بدون تانل** هم استفاده کنید.

## 🛠 دستورها

بعد از نصب، دستور `idont-tunnel` در دسترس است. بدون آرگومان، یک **منوی تعاملی** باز می‌شود.

| دستور | کار |
|---|---|
| `idont-tunnel` | منوی تعاملی |
| `idont-tunnel status [--json]` | وضعیت سرویس و اتصال سرور خارج |
| `idont-tunnel doctor` | بررسی سلامت: باینری، سرویس، پورت‌ها و خطاهای اخیر |
| `idont-tunnel link` | نمایش دوباره‌ی لینک تانل |
| `idont-tunnel add-forward PORT[:NAME]` | افزودن پورت فوروارد جدید |
| `idont-tunnel remove-forward PORT\|NAME` | حذف پورت فوروارد |
| `idont-tunnel logs [N\|-f]` | لاگ سرویس (`-f` برای زنده) |
| `idont-tunnel client-config` | ساخت کانفیگ کلاینت برای سرور خارج |
| `idont-tunnel update` | به‌روزرسانی باینری rathole |
| `idont-tunnel self-update` | به‌روزرسانی خود اسکریپت از GitHub |
| `idont-tunnel restart` | ریستارت سرویس |
| `idont-tunnel uninstall [--purge]` | حذف (با `--purge` تنظیمات هم پاک می‌شود) |

## 🔌 پورت‌ها

- **پورت تانل** و **پورت فوروارد** باید متفاوت و آزاد باشند؛ اسکریپت تداخل را چک می‌کند.
- در UFW و firewalld خودکار باز می‌شوند. اگر فایروال پنل دیتاسنتر دارید، پورت TCP را آنجا هم باز کنید.

## 🔒 امنیت

- ارتباط تانل با **Noise (ChaCha20-Poly1305)** رمزنگاری و با توکن یکتا احراز هویت می‌شود.
- توکن و کلید خصوصی فقط در فایل‌هایی با دسترسی محدود ذخیره می‌شوند (`/etc/idont-tunnel`).
- سرویس با یک کاربر سیستمی بدون دسترسی و با محدودیت‌های systemd اجرا می‌شود.
- لینک تانل را **محرمانه نگه دارید**؛ هر کس آن را داشته باشد می‌تواند به تانل وصل شود.
- تنظیم BBR و بافرهای شبکه برای سرعت بهتر انجام می‌شود، و keep-alive و nodelay روی تانل فعال است تا اتصال‌ها پایدار و کم‌تأخیر بمانند.
- **نگهبان (watchdog):** هر ۴۵ ثانیه سلامت تانل را چک می‌کند و در صورت افتادن، حداکثر هر ۲ دقیقه یک بار ریستارتش می‌کند.

## 🌐 اگر GitHub از سرور ایران باز نشد

باینری rathole را خودتان روی سرور بگذارید:

```bash
ITUN_RATHOLE_BIN=/root/rathole bash install.sh install
```

یا آدرس دلخواه بدهید: `ITUN_RATHOLE_URL=<آدرس zip>` یا یک آینه: `ITUN_MIRROR=<آدرس پایه>`.
برای تأیید یکپارچگی فایل: `ITUN_RATHOLE_SHA256=<هش>`.

## 🩺 عیب‌یابی

اول این را بزنید:

```bash
idont-tunnel doctor
```

| نشانه | معنی و راه‌حل |
|---|---|
| `tunnel port NOT listening` | سرویس بالا نیامده؛ `idont-tunnel logs` را ببینید |
| `forward ... not open yet` | سرور خارج هنوز وصل نشده؛ لینک را در پنل وارد کنید و پورت تانل را در فایروال باز کنید |
| `port ... already in use` | پورت را سرویس دیگری گرفته؛ پورت دیگری انتخاب کنید |
| دانلود شکست خورد | بخش «اگر GitHub باز نشد» را ببینید |

## 🧩 برای توسعه‌دهنده‌ها (قرارداد لینک)

لینک تانل به شکل `idont-tunnel://v1/<base64url(JSON)>` است:

```json
{"v":1,"engine":"rathole","host":"…","port":24001,"token":"…","pubkey":"…"}
```

کانفیگ کلاینت سمت خارج را می‌توان با `idont-tunnel client-config --link <لینک> --service NAME=PORT` ساخت.

## 🙏 قدردانی

موتور تانل: [rathole](https://github.com/rathole-org/rathole) (Apache-2.0).

</div>
