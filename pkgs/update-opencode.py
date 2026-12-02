#!/usr/bin/env python3
"""Pin the OpenCode V2 Linux binary from its stable channel and npm integrity record."""

import json
from pathlib import Path
import re
from urllib.request import Request, urlopen


FEED = "https://opencode.ai/update/api/latest/cli/npm"
REGISTRY = "https://registry.npmjs.org"
PLATFORM_PACKAGE = "@opencode/cli-linux-x64"
PIN = Path(__file__).with_name("opencode-bin") / "release.json"


def fetch_json(url):
    request = Request(url, headers={"User-Agent": "nix-opencode-release-updater"})
    with urlopen(request, timeout=60) as response:
        return json.load(response)


def stable_version(feed, current):
    version = feed["version"]
    if (
        feed["channel"] != "latest"
        or feed["name"] != "cli"
        or feed["distribution"] != "npm"
        or feed["active"] is not True
        or feed["metadata"]["package"] != "@opencode/cli"
        or not re.fullmatch(r"2\.[0-9]+\.[0-9]+", version)
    ):
        raise ValueError(f"Not a stable OpenCode V2 CLI release: {version!r}")
    if tuple(map(int, version.split("."))) < tuple(map(int, current["version"].split("."))):
        raise ValueError(f"Refusing to downgrade OpenCode to {version}")
    return version


def release_pin(version, package, current):
    if package["name"] != PLATFORM_PACKAGE or package["version"] != version:
        raise ValueError(f"Unexpected npm package for OpenCode {version}")
    dist = package["dist"]
    url = f"{REGISTRY}/{PLATFORM_PACKAGE}/-/cli-linux-x64-{version}.tgz"
    if dist["tarball"] != url:
        raise ValueError(f"Unexpected OpenCode tarball URL: {dist['tarball']!r}")
    digest = dist.get("integrity")
    if not isinstance(digest, str) or not re.fullmatch(r"sha512-[A-Za-z0-9+/]{86}==", digest):
        raise ValueError(f"Missing or invalid npm SHA-512 for OpenCode {version}")
    if version == current["version"] and digest != current["hash"]:
        raise ValueError(f"Checksum changed for existing OpenCode {version}")
    return {"version": version, "hash": digest}


def main():
    current = json.loads(PIN.read_text())
    version = stable_version(fetch_json(FEED), current)
    package = fetch_json(f"{REGISTRY}/@opencode%2fcli-linux-x64/{version}")
    updated = release_pin(version, package, current)
    if updated != current:
        PIN.write_text(json.dumps(updated, indent=2) + "\n")
    print(f"OpenCode: {version}")


if __name__ == "__main__":
    main()
