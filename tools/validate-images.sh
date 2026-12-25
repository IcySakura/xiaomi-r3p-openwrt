#!/bin/bash
# Sanity-check built Xiaomi Mi Router 3 Pro (R3P) images and manifest.
set -euo pipefail

DEST=${1:?usage: validate-images.sh OUT_DIR PROFILE}
PROFILE=${2:-default}

SYSUP=$(ls "$DEST"/*squashfs-sysupgrade.bin 2>/dev/null | head -n1 || true)
MANIFEST=$(ls "$DEST"/*.manifest 2>/dev/null | head -n1 || true)

[ -f "$SYSUP" ] || { echo "ERROR: missing squashfs-sysupgrade.bin in $DEST" >&2; exit 1; }
[ -f "$MANIFEST" ] || { echo "ERROR: missing .manifest in $DEST" >&2; exit 1; }

SIZE=$(stat -c%s "$SYSUP")
# Must be > 8 MiB and < 64 MiB (R3P ubi partition is ~245 MiB)
[ "$SIZE" -gt 8388608 ] || { echo "ERROR: sysupgrade image unexpectedly small: $SIZE B" >&2; exit 1; }
[ "$SIZE" -lt 67108864 ] || { echo "ERROR: sysupgrade image unexpectedly large: $SIZE B" >&2; exit 1; }

# Verify sysupgrade tar header contains board metadata for xiaomi,mi-router-3-pro
tar -tf "$SYSUP" | grep -q "sysupgrade-xiaomi_mi-router-3-pro/" || {
	echo "ERROR: missing sysupgrade-xiaomi_mi-router-3-pro/ inside $SYSUP" >&2
	exit 1
}

# Verify kernel fits comfortably inside 4 MiB mtd8 kernel partition
KSIZE=$(tar -xOf "$SYSUP" sysupgrade-xiaomi_mi-router-3-pro/kernel | wc -c)
[ "$KSIZE" -gt 1048576 ] && [ "$KSIZE" -le 4194304 ] || {
	echo "ERROR: kernel size $KSIZE B outside safe (1..4 MiB) bounds for mtd8!" >&2
	exit 1
}

# Check critical packages in manifest
req_common="luci-theme-footstrap luci-mod-dashboard luci-ssl kmod-tcp-bbr kmod-sched curl usign jsonfilter ucode-mod-fs"
req_default="dnsmasq-full cloudflared luci-app-cloudflared ddns-scripts-cloudflare luci-app-ddns luci-app-passwall xray-core sing-box chinadns-ng v2ray-geoip v2ray-geosite microsocks kmod-nft-tproxy kmod-nft-socket"
req="$req_common"
[ "$PROFILE" = "default" ] && req="$req $req_default"

missing=""
for pkg in $req; do
	grep -q "^${pkg} - " "$MANIFEST" || missing="$missing $pkg"
done
[ -z "$missing" ] || { echo "ERROR: missing required packages in manifest:$missing" >&2; exit 1; }

if [ "$PROFILE" = "default" ]; then
	if grep -q "^dnsmasq - " "$MANIFEST"; then
		echo "ERROR: base dnsmasq should be replaced by dnsmasq-full!" >&2
		exit 1
	fi
fi

echo "OK: $(basename "$SYSUP") (${SIZE} B, kernel ${KSIZE} B) — all checks passed"
