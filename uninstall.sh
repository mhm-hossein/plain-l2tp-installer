#!/usr/bin/env bash
set -euo pipefail

# Remove the plain L2TP server installed by install.sh.

if [[ $EUID -ne 0 ]]; then
  echo "Run as root: sudo bash $0" >&2
  exit 1
fi

systemctl stop xl2tpd 2>/dev/null || true
systemctl disable xl2tpd 2>/dev/null || true

sed -i '/^modem[0-9a-f]*[[:space:]]/d' /etc/ppp/chap-secrets 2>/dev/null || true
rm -f /etc/xl2tpd/l2tp-secrets /root/plain-l2tp-credentials.txt

iptables -t nat -D POSTROUTING -s 10.10.10.0/24 -j MASQUERADE 2>/dev/null || true
iptables -D INPUT -p udp --dport 1701 -j ACCEPT 2>/dev/null || true
iptables -D FORWARD -s 10.10.10.0/24 -j ACCEPT 2>/dev/null || true
iptables -D FORWARD -d 10.10.10.0/24 -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true

echo "Plain L2TP removed. xl2tpd package left installed; remove with: apt-get remove xl2tpd"
