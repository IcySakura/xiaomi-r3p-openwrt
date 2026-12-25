# OpenWrt for the Xiaomi Mi Router 3 Pro (R3P)

> [!CAUTION]
> This repository is **AI-assisted** and has undergone only **limited human review**. Inspect changes and test carefully before flashing.

Automated, reproducible **OpenWrt `25.12.x`** firmware builds for the **Xiaomi Mi Router 3 Pro** (`xiaomi,mi-router-3-pro`, `ramips/mt7621`), built via the official OpenWrt Image Builder with signed releases and an in-LuCI **Firmware Update** page (`System → Firmware Update`).

> [!WARNING]
> Unlike dual-slot routers, the Mi Router 3 Pro uses **single-slot `kernel` + `ubi`** flash under OpenWrt (no automatic A/B U-Boot rollback). Always keep a fresh backup before upgrading.

## Profiles

- **`default`**: Full router build
  - Modern UI: **`luci-theme-footstrap`** + **`luci-mod-dashboard`** + HTTPS (`luci-ssl`)
  - **`dnsmasq-full`** (replacing base `dnsmasq`)
  - **PassWall** (`luci-app-passwall`, `xray-core`, `xray-plugin`, `sing-box`, `chinadns-ng`, `dns2socks`, `geoview`, `microsocks`, `v2ray-geoip`, `v2ray-geosite`) with cryptographically verified PassWall `25.12` APK feed pre-configured
  - **Cloudflare Tunnel** (`cloudflared`, `luci-app-cloudflared`)
  - **Dynamic DNS** (`ddns-scripts`, `ddns-scripts-cloudflare`, `ddns-scripts-services`, `luci-app-ddns`)
  - Performance tuning: **`kmod-tcp-bbr`** + **`kmod-sched` (`sch_fq`)** + PPPoE `tcp_mtu_probing=1` + socket buffer defaults (`overlays/common/etc/sysctl.d/99-r3p-tuning.conf`)
  - Signed OTA updates (`r3p-ota`, *System → Firmware Update* + Dashboard update notice)
- **`minimal`**: Clean OpenWrt + `luci-theme-footstrap` + `luci-mod-dashboard` + HTTPS + BBR/FQ + OTA updates (no PassWall / Cloudflared / DDNS).

## Local Build

```bash
scripts/build.sh --profile default
```

## Signing Releases in GitHub Actions

Public key: `keys/release.pub`. Add the matching secret key (kept locally in `keys/release.sec`, never committed) as repository secret **`USIGN_SECRET_KEY`** so CI signs every release's `sha256sums.sig`.

## Upstream Sources

- Official OpenWrt Image Builder (`upstream/openwrt.conf`)
- Signed PassWall APK builds (`upstream/passwall.conf`, key from `moetayuko/openwrt-passwall-build`)
