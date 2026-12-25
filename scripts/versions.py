#!/usr/bin/env python3
"""Version metadata and release notes for xiaomi-r3p-openwrt builds."""
import json
import os
import re
import sys

TOP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read_conf(path):
    conf = {}
    with open(path) as f:
        for line in f:
            m = re.match(r"^([A-Z_]+)=(.*)$", line.strip())
            if m:
                conf[m.group(1)] = m.group(2)
    return conf


def components(repo_url, repo_commit):
    owrt = read_conf(os.path.join(TOP, "upstream", "openwrt.conf"))
    pw = read_conf(os.path.join(TOP, "upstream", "passwall.conf"))
    return [
        {
            "id": "openwrt",
            "name": "OpenWrt",
            "version": owrt["OPENWRT_VERSION"],
            "release": owrt["OPENWRT_VERSION"],
            "release_url": f"https://openwrt.org/releases/{owrt['OPENWRT_VERSION'].rsplit('.', 1)[0]}/notes-{owrt['OPENWRT_VERSION']}",
            "url": f"{owrt['OPENWRT_BASE_URL']}/{owrt['OPENWRT_VERSION']}/targets/{owrt['OPENWRT_TARGET']}/",
            "commit": owrt["OPENWRT_VERSION"],
        },
        {
            "id": "passwall",
            "name": "PassWall Feed",
            "version": pw["PASSWALL_SERIES"],
            "release": f"packages-{pw['PASSWALL_SERIES']}",
            "release_url": "https://github.com/moetayuko/openwrt-passwall-build",
            "url": f"{pw['PASSWALL_BASE_URL']}/packages-{pw['PASSWALL_SERIES']}/{pw['PASSWALL_ARCH']}/",
            "commit": pw["PASSWALL_SERIES"],
        },
        {
            "id": "repo",
            "name": "xiaomi-r3p-openwrt",
            "version": repo_commit[:7],
            "release": None,
            "release_url": None,
            "url": repo_url if repo_url.startswith("https://github.com/") and "unknown/unknown" not in repo_url else None,
            "commit": repo_commit,
        },
    ]


def parse_manifest(path):
    pkgs = {}
    if not os.path.isfile(path):
        return pkgs
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            parts = line.split(" - ", 1)
            if len(parts) == 2:
                pkgs[parts[0].strip()] = parts[1].strip()
    return pkgs


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "components":
        print(json.dumps(components(sys.argv[2], sys.argv[3]), indent=2))
    elif cmd == "versions":
        with open(sys.argv[2]) as f:
            comps = json.load(f)
        pkgs = parse_manifest(sys.argv[3])
        profile, release = sys.argv[4], sys.argv[5]
        print(json.dumps({
            "release": release,
            "profile": profile,
            "components": comps,
            "packages": pkgs,
        }, indent=2, sort_keys=True))
    elif cmd == "notes":
        new = json.load(open(sys.argv[2]))
        old = json.load(open(sys.argv[3]))
        old_tag = sys.argv[4]
        profile = new.get("profile", "default")
        op, np = old.get("packages", {}), new.get("packages", {})
        upd = sorted(k for k in np if k in op and np[k] != op[k])
        add = sorted(k for k in np if k not in op)
        rem = sorted(k for k in op if k not in np)
        print(f"### Profile `{profile}` (vs `{old_tag}`)")
        if not (upd or add or rem):
            print("- No package changes.")
            return
        if upd:
            print(f"- **Updated ({len(upd)}):** " + ", ".join(f"`{k}` ({op[k]} → {np[k]})" for k in upd[:25]) + (" …" if len(upd) > 25 else ""))
        if add:
            print(f"- **Added ({len(add)}):** " + ", ".join(f"`{k}` ({np[k]})" for k in add[:25]) + (" …" if len(add) > 25 else ""))
        if rem:
            print(f"- **Removed ({len(rem)}):** " + ", ".join(f"`{k}`" for k in rem[:25]) + (" …" if len(rem) > 25 else ""))
        print()
    else:
        sys.exit(2)


if __name__ == "__main__":
    main()
