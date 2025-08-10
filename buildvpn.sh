#!/bin/bash

set -e

echo "[*] Installing dependencies..."
apt update
apt install -y docker.io wireguard-tools net-tools iproute2 iptables-persistent

echo "[*] Enabling IP forwarding..."
sysctl -w net.ipv4.ip_forward=1
sysctl -w net.ipv4.conf.all.src_valid_mark=1
cat <<EOF > /etc/sysctl.d/99-wg.conf
net.ipv4.ip_forward=1
net.ipv4.conf.all.src_valid_mark=1
EOF
sysctl --system

echo "[*] Creating persistent WireGuard config directory..."
mkdir -p ~/.wg-easy

echo "[*] Removing any existing wg-easy container..."
docker rm -f wg-easy 2>/dev/null || true

echo "[*] Running wg-easy container..."
docker run -d \
  --network host \
  -e INSECURE=true \
  --name wg-easy \
  -v ~/.wg-easy:/etc/wireguard \
  -v /lib/modules:/lib/modules:ro \
  -p 51820:51820/udp \
  -p 51821:51821/tcp \
  --cap-add NET_ADMIN \
  --cap-add SYS_MODULE \
  --restart unless-stopped \
  ghcr.io/wg-easy/wg-easy:15

# Auto-detect the public interface for NAT
PUB_IFACE=$(ip route get 8.8.8.8 | awk '{for(i=1;i<=NF;i++) if ($i=="dev") print $(i+1)}')

echo "[*] Setting up iptables NAT on interface: $PUB_IFACE"
iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o "$PUB_IFACE" -j MASQUERADE
iptables -A FORWARD -i wg0 -j ACCEPT
iptables -A FORWARD -o wg0 -j ACCEPT

echo "[*] Saving iptables rules to make them persistent..."
iptables-save > /etc/iptables/rules.v4

echo "[✓] WG-Easy is deployed and iptables rules are persistent."
echo "Visit: http://$(hostname -I | awk '{print $1}'):51821"
