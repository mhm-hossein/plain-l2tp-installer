# Plain L2TP Installer

نصب آسان سرور **L2TP خالی (بدون IPsec)** روی اوبونتو/دبیان، برای مودم‌هایی مثل Huawei H155-381 که VPN داخلی‌شان فقط L2TP/PPTP خالی است و IPsec ندارند.

One-command installer for a **plain L2TP (no IPsec)** server on Ubuntu/Debian, for modems like the Huawei H155-381 whose built-in VPN client only supports plain L2TP/PPTP.

## نصب / Install

روی سرور خارجی (روت):

```bash
bash <(curl -Ls https://raw.githubusercontent.com/mhm-hossein/plain-l2tp-installer/main/install.sh)
```

اسکریپت خودش همه‌چیز را انجام می‌دهد: نصب xl2tpd و ppp، ساخت یوزر و رمز تصادفی، NAT و فورواردینگ، باز کردن پورت UDP 1701، و حذف قانون‌های قدیمی nft که L2TP بدون IPsec را drop می‌کردند. در پایان مقادیری که باید در پنل مودم وارد کنید چاپ می‌شود و در `/root/plain-l2tp-credentials.txt` هم ذخیره می‌شود.

## تنظیمات مودم هواوی / Huawei modem settings

در پنل مودم: **Advanced ← Router ← VPN**

| فیلد | مقدار |
|---|---|
| Enable VPN | تیک‌خورده |
| Connection type | L2TP VPN client |
| LNS address | آی‌پی سرور (بدون پورت) |
| Hostname | `modem` |
| Tunnel password | خروجی اسکریپت |
| PPP user name / password | خروجی اسکریپت |
| Authentication | Auto |

## نکته‌ها / Notes

- ⚠️ L2TP خالی **رمزنگاری ندارد**؛ ترافیک بین مودم و سرور در مسیر خواناست (سایت‌های HTTPS خودشان امن‌اند). برای کار حساس استفاده نکنید.
- اگر روی سرور L2TP/IPsec فعال باشد، اسکریپت IPsec را خاموش می‌کند چون جلوی L2TP خالی را می‌گیرد؛ اکانت قبلی IPsec دیگر کار نمی‌کند.
- حالت `force userspace` فعال است تا روی سرورهایی که پلاگین کرنل `pppol2tp.so` ندارند هم کار کند.
- برای ساخت رمز تازه، اسکریپت را دوباره اجرا کنید؛ یوزر قبلی حذف و یوزر جدید ساخته می‌شود.
- حذف کامل: `bash <(curl -Ls https://raw.githubusercontent.com/mhm-hossein/plain-l2tp-installer/main/uninstall.sh)`

## عیب‌یابی / Troubleshooting

- وصل نمی‌شود؟ روی سرور: `journalctl -u xl2tpd -n 30 --no-pager`
- ببینید درخواست مودم می‌رسد یا نه: `timeout 30 tcpdump -ni any udp port 1701` و هم‌زمان VPN مودم را خاموش/روشن کنید. اگر هیچ بسته‌ای نیامد، اپراتور پورت UDP 1701 را بسته است.
- اگر بسته می‌رسد ولی لاگی نیست، احتمالاً قانون nft قدیمی پورت را drop می‌کند: `nft list ruleset | grep 1701`

## License

MIT
