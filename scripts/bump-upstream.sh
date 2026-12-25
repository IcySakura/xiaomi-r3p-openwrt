#!/bin/bash
# Check for the newest OpenWrt 25.12.x release matching upstream/openwrt.conf.
set -euo pipefail

TOP=$(cd "$(dirname "$0")/.." && pwd)
CONF="$TOP/upstream/openwrt.conf"
. "$CONF"

SERIES=${OPENWRT_VERSION%.*}
OLD=$OPENWRT_VERSION
NEW=$(curl -fsSL "$OPENWRT_BASE_URL/" | grep -oE "href=\"${SERIES}\.[0-9]+/" | sed 's/href="//;s/\///' | sort -V | tail -n1)
[ -n "$NEW" ] || { echo "could not resolve latest ${SERIES}.x release" >&2; exit 1; }

changed=false
if [ "$OLD" != "$NEW" ]; then
	sed -i "s/^OPENWRT_VERSION=.*/OPENWRT_VERSION=$NEW/" "$CONF"
	changed=true
	echo "OpenWrt updated: $OLD -> $NEW"
else
	echo "Already on OpenWrt $OLD"
fi

if [ -n "${GITHUB_OUTPUT:-}" ]; then
	echo "changed=$changed" >> "$GITHUB_OUTPUT"
	echo "version=$NEW" >> "$GITHUB_OUTPUT"
fi
