#!/bin/bash
# Reproducible OpenWrt Image Builder build for the Xiaomi Mi Router 3 Pro (R3P).
#
#   scripts/build.sh [--profile NAME]... [--overlay DIR]...
#
# Downloads and SHA-256-verifies the official OpenWrt Image Builder pinned in
# upstream/openwrt.conf, adds the cryptographically verified PassWall APK feed
# from upstream/passwall.conf (for profiles that need it), overlays common +
# profile files (including r3p-ota), and builds sysupgrade/factory images.
#
# Environment:
#   IB_DIR      cached Image Builder directory (default: build/imagebuilder)
#   OUT         output directory (default: out)
#   OTA_REPO    GitHub owner/name embedded in /etc/r3p/build-info
#   RELEASE_TAG release tag embedded in /etc/r3p/build-info
set -euo pipefail

# Drop PATH entries containing spaces (e.g. Windows paths in WSL) that break host find -execdir
PATH=$(echo "$PATH" | tr ':' '\n' | grep -v -e '^/mnt/' -e ' ' | paste -sd: -)
export PATH=${PATH:-/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin}

TOP=$(cd "$(dirname "$0")/.." && pwd)
BUILD_DIR=${BUILD_DIR:-$TOP/build}
OUT=${OUT:-$TOP/out}
PROFILES=()
OVERLAYS=()

while [ $# -gt 0 ]; do
	case "$1" in
	--profile) PROFILES+=("$2"); shift ;;
	--overlay) OVERLAYS+=("$(cd "$2" && pwd)"); shift ;;
	*) echo "usage: $0 [--profile NAME]... [--overlay DIR]..." >&2; exit 2 ;;
	esac
	shift
done
[ ${#PROFILES[@]} -gt 0 ] || PROFILES=(default)
for p in "${PROFILES[@]}"; do
	[ -f "$TOP/profiles/$p.packages" ] || { echo "no such profile: profiles/$p.packages" >&2; exit 2; }
done

. "$TOP/upstream/openwrt.conf"
. "$TOP/upstream/passwall.conf"

REPO_COMMIT=$(git -C "$TOP" rev-parse --verify -q --short=12 HEAD 2>/dev/null || echo unknown)
FULL_COMMIT=$(git -C "$TOP" rev-parse --verify -q HEAD 2>/dev/null || echo unknown)
OTA_REPO=${OTA_REPO:-}
RELEASE_TAG=${RELEASE_TAG:-}

IB_NAME="openwrt-imagebuilder-${OPENWRT_VERSION}-${OPENWRT_TARGET_PATH}.Linux-x86_64"
IB_ARCHIVE="${IB_NAME}.tar.zst"
IB_URL="${OPENWRT_BASE_URL}/${OPENWRT_VERSION}/targets/${OPENWRT_TARGET}"
IB_DIR=${IB_DIR:-$BUILD_DIR/$IB_NAME}

mkdir -p "$BUILD_DIR" "$OUT"

fetch() {
	curl -fsSL --connect-timeout 30 --retry 5 --retry-all-errors --retry-delay 5 \
		-o "$2" "$1"
}

if [ ! -d "$IB_DIR" ] || [ ! -f "$IB_DIR/Makefile" ]; then
	echo ">>> Downloading OpenWrt ${OPENWRT_VERSION} Image Builder (${OPENWRT_TARGET})"
	fetch "$IB_URL/sha256sums" "$BUILD_DIR/sha256sums"
	fetch "$IB_URL/$IB_ARCHIVE" "$BUILD_DIR/$IB_ARCHIVE"
	(cd "$BUILD_DIR" && grep " \*\{0,1\}${IB_ARCHIVE}\$" sha256sums | sha256sum -c -)
	tar --zstd -xf "$BUILD_DIR/$IB_ARCHIVE" -C "$BUILD_DIR"
	IB_DIR="$BUILD_DIR/$IB_NAME"
fi

# Install PassWall public key into Image Builder keys/ so apk verifies signatures
cp "$TOP/keys/$PASSWALL_KEY_FILE" "$IB_DIR/keys/$PASSWALL_KEY_FILE"

# Keep base OpenWrt repositories clean in repositories.orig
[ -f "$IB_DIR/repositories.orig" ] || cp "$IB_DIR/repositories" "$IB_DIR/repositories.orig"

# Verify PassWall APK indexes cryptographically before trusting them
PW_LUCI_URL="${PASSWALL_BASE_URL}/packages-${PASSWALL_SERIES}/${PASSWALL_ARCH}/passwall_luci/packages.adb"
PW_PKGS_URL="${PASSWALL_BASE_URL}/packages-${PASSWALL_SERIES}/${PASSWALL_ARCH}/passwall_packages/packages.adb"
APK_BIN="$IB_DIR/staging_dir/host/bin/apk"
PW_TMP=$(mktemp -d)
trap 'rm -rf "$PW_TMP"' EXIT
echo ">>> Verifying PassWall ${PASSWALL_SERIES} (${PASSWALL_ARCH}) APK feed signatures"
fetch "$PW_LUCI_URL" "$PW_TMP/passwall_luci.adb"
fetch "$PW_PKGS_URL" "$PW_TMP/passwall_packages.adb"
"$APK_BIN" --keys-dir "$TOP/keys" --no-logfile verify "$PW_TMP/passwall_luci.adb"
"$APK_BIN" --keys-dir "$TOP/keys" --no-logfile verify "$PW_TMP/passwall_packages.adb"

# Build each profile
for PROFILE in "${PROFILES[@]}"; do
	echo ">>> Building profile: $PROFILE"
	PKGS=$(sed 's/#.*//' "$TOP/profiles/$PROFILE.packages" | tr '\n' ' ' | sed 's/  */ /g; s/^ //; s/ $//')

	if [ -f "$TOP/overlays/$PROFILE/etc/apk/repositories.d/passwall.list" ]; then
		{
			cat "$IB_DIR/repositories.orig"
			echo "$PW_LUCI_URL"
			echo "$PW_PKGS_URL"
		} > "$IB_DIR/repositories"
	else
		cp "$IB_DIR/repositories.orig" "$IB_DIR/repositories"
	fi

	FILES_DIR="$PW_TMP/files-$PROFILE"
	rm -rf "$FILES_DIR"
	mkdir -p "$FILES_DIR/etc/r3p"
	cp -a "$TOP/overlays/common/." "$FILES_DIR/"
	[ -d "$TOP/overlays/$PROFILE" ] && cp -a "$TOP/overlays/$PROFILE/." "$FILES_DIR/"
	for o in "${OVERLAYS[@]}"; do cp -a "$o/." "$FILES_DIR/"; done
	[ ! -s "$TOP/keys/release.pub" ] || cp "$TOP/keys/release.pub" "$FILES_DIR/etc/r3p/release.pub"
	chmod 0755 "$FILES_DIR/usr/sbin/r3p-ota" "$FILES_DIR/etc/uci-defaults/99-r3p-defaults"
	cp "$TOP/profiles/$PROFILE.packages" "$FILES_DIR/etc/r3p/profile.packages"

	python3 -I "$TOP/scripts/versions.py" components \
		"https://github.com/${OTA_REPO:-unknown/unknown}" "$FULL_COMMIT" \
		> "$FILES_DIR/etc/r3p/components.json"

	cat > "$FILES_DIR/etc/r3p/build-info" <<-EOF
		PROFILE=$PROFILE
		RELEASE_TAG=$RELEASE_TAG
		OTA_REPO=$OTA_REPO
		OPENWRT_VERSION=$OPENWRT_VERSION
		REPO_COMMIT=$REPO_COMMIT
		BUILD_DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ)
	EOF

	BIN_DIR="$IB_DIR/bin/targets/$OPENWRT_TARGET"
	rm -f "$BIN_DIR"/*"${OPENWRT_PROFILE}"*

	mkdir -p "$IB_DIR/tmp"
	make -C "$IB_DIR" image \
		PROFILE="$OPENWRT_PROFILE" \
		PACKAGES="$PKGS" \
		FILES="$FILES_DIR" \
		EXTRA_IMAGE_NAME="$PROFILE"

	DEST="$OUT/$PROFILE"
	rm -rf "$DEST"
	mkdir -p "$DEST"
	cp "$BIN_DIR"/*"${OPENWRT_PROFILE}"* "$DEST/"
	[ -f "$BIN_DIR/profiles.json" ] && cp "$BIN_DIR/profiles.json" "$DEST/"
	cp "$FILES_DIR/etc/r3p/build-info" "$DEST/build-info"

	MANIFEST=$(ls "$DEST"/*.manifest 2>/dev/null | head -n1 || true)
	python3 -I "$TOP/scripts/versions.py" versions \
		"$FILES_DIR/etc/r3p/components.json" "${MANIFEST:-/dev/null}" "$PROFILE" "$RELEASE_TAG" \
		> "$DEST/versions.json"

	(cd "$DEST" && sha256sum -- *"${OPENWRT_PROFILE}"* > sha256sums)
	"$TOP/tools/validate-images.sh" "$DEST" "$PROFILE"
	echo ">>> Built and validated: $DEST"
done
