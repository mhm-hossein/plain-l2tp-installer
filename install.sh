#!/usr/bin/env bash
set -euo pipefail

# Plain L2TP (no IPsec) server installer for Huawei CPE modems and other
# clients that only support plain L2TP/PPTP.
#
# One-line install (Ubuntu/Debian, run as root):
#   bash <(curl -Ls https://raw.githubusercontent.com/mhm-hossein/plain-l2tp-installer/main/install.sh)
#
# WARNING: plain L2TP has no encryption. Traffic between client and server
# is readable on the path (HTTPS sites still protect themselves).

if [[ $EUID -ne 0 ]]; then
  echo "Run as root: sudo bash $0" >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" \
  xl2tpd ppp iptables iproute2 openssl curl

# Existing IPsec can intercept/drop plain L2TP. Stop it if present.
for svc in strongswan strongswan-starter ipsec; do
  if systemctl list-unit-files "$svc.service" >/dev/null 2>&1; then
    systemctl stop "$svc" 2>/dev/null || true
    systemctl disable "$svc" 2>/dev/null || true
  fi
done

mkdir -p /etc/xl2tpd /etc/ppp
for f in /etc/xl2tpd/xl2tpd.conf /etc/ppp/options.xl2tpd /etc/ppp/chap-secrets; do
  [[ -f "$f" ]] && cp -a "$f" "$f.bak.$(date +%Y%m%d%H%M%S)"
done

PPP_USER="modem$(openssl rand -hex 3)"
PPP_PASS="$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-20)"
TUNNEL_PASS="$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-20)"

cat > /etc/xl2tpd/xl2tpd.conf <<EOF
[global]
port = 1701
force userspace = yes
access control = no

[lns default]
ip range = 10.10.10.2-10.10.10.50
local ip = 10.10.10.1
require chap = yes
refuse pap = yes
require authentication = yes
challenge = no
name = l2tp
ppp debug = no
pppoptfile = /etc/ppp/options.xl2tpd
length bit = yes
EOF

cat > /etc/ppp/options.xl2tpd <<'EOF'
ipcp-accept-local
ipcp-accept-remote
ms-dns 1.1.1.1
ms-dns 8.8.8.8
noccp
auth
crtscts
idle 1800
mtu 1400
mru 1400
nodefaultroute
lock
proxyarp
connect-delay 5000
EOF

# Remove old modem users created by this script, then add the new one.
touch /etc/ppp/chap-secrets
sed -i '/^modem[0-9a-f]*[[:space:]]/d' /etc/ppp/chap-secrets
printf '%s * %s *\n' "$PPP_USER" "$PPP_PASS" >> /etc/ppp/chap-secrets
chmod 600 /etc/ppp/chap-secrets

# L2TP tunnel secret file (used if tunnel authentication is enabled by client).
printf '%s * %s\n' "$PPP_USER" "$TUNNEL_PASS" > /etc/xl2tpd/l2tp-secrets
chmod 600 /etc/xl2tpd/l2tp-secrets

sysctl -w net.ipv4.ip_forward=1 >/dev/null
grep -q '^net.ipv4.ip_forward=1' /etc/sysctl.conf || echo 'net.ipv4.ip_forward=1' >> /etc/sysctl.conf

WAN_IF="$(ip route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -1)"
iptables -t nat -C POSTROUTING -s 10.10.10.0/24 -o "$WAN_IF" -j MASQUERADE 2>/dev/null || \
  iptables -t nat -A POSTROUTING -s 10.10.10.0/24 -o "$WAN_IF" -j MASQUERADE
iptables -C INPUT -p udp --dport 1701 -j ACCEPT 2>/dev/null || iptables -A INPUT -p udp --dport 1701 -j ACCEPT
iptables -C FORWARD -s 10.10.10.0/24 -j ACCEPT 2>/dev/null || iptables -A FORWARD -s 10.10.10.0/24 -j ACCEPT
iptables -C FORWARD -d 10.10.10.0/24 -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || \
  iptables -A FORWARD -d 10.10.10.0/24 -m state --state RELATED,ESTABLISHED -j ACCEPT

if command -v ufw >/dev/null 2>&1; then
  ufw allow 1701/udp >/dev/null 2>&1 || true
fi

# Old L2TP/IPsec nft rules may drop plain L2TP: remove "udp dport 1701 drop".
if command -v nft >/dev/null 2>&1; then
  while read -r fam table chain handle; do
    [[ -n "${handle:-}" ]] && nft delete rule "$fam" "$table" "$chain" handle "$handle" 2>/dev/null || true
  done < <(nft -a list ruleset 2>/dev/null | awk '
    /^table / {fam=$2; table=$3}
    /chain / {chain=$2}
    /udp dport 1701 drop/ {for(i=1;i<=NF;i++) if($i=="handle") print fam, table, chain, $(i+1)}
  ')
fi

systemctl enable xl2tpd >/dev/null
systemctl restart xl2tpd
sleep 2
systemctl --no-pager --full status xl2tpd | head -20
ss -lunp | grep ':1701' || true

SERVER_IP="$(curl -fsS https://api.ipify.org || hostname -I | awk '{print $1}')"
cat > /root/plain-l2tp-credentials.txt <<EOF
LNS address:     $SERVER_IP
Hostname:        modem
Tunnel password: $TUNNEL_PASS
PPP user name:   $PPP_USER
PPP password:    $PPP_PASS
Authentication:  Auto (or CHAP)
EOF
chmod 600 /root/plain-l2tp-credentials.txt
cat <<EOF

============================================================
Plain L2TP is ready. Enter these in the Huawei modem panel:
  LNS address:        $SERVER_IP
  Hostname:           modem
  Tunnel password:    $TUNNEL_PASS
  PPP user name:      $PPP_USER
  PPP password:       $PPP_PASS
  Authentication:     Auto (or CHAP)
============================================================
EOF
