#!/usr/bin/env python3
"""Pin official Herdr Linux release archives without running their installers."""

import json
from pathlib import Path
import re
from urllib.request import Request, urlopen


ORIGIN = "https://releases.herdr.dev"
TARGET = "linux-x86_64"
PIN = Path(__file__).with_name("herdr-releases.json")


def version_key(version):
    if not isinstance(version, str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError(f"Invalid stable Herdr version: {version!r}")
    return tuple(map(int, version.split(".")))


def fetch_manifest(component):
    # The release endpoint rejects urllib's default user agent.
    request = Request(f"{ORIGIN}/{component}/latest.json", headers={"User-Agent": "herdr-release-updater/1.0"})
    with urlopen(request, timeout=60) as response:
        return json.load(response)


def release_pin(component, manifest, current):
    version = manifest["version"]
    if version_key(version) < version_key(current["version"]):
        raise ValueError(f"Refusing to downgrade Herdr {component} to {version}")
    target = manifest["targets"][TARGET]
    url = f"{ORIGIN}/{component}/{version}/herdr-{component}-{TARGET}.tar.gz"
    if target["url"] != url:
        raise ValueError(f"Unexpected Herdr {component} archive URL: {target['url']!r}")
    checksum = target["sha256"]
    if not isinstance(checksum, str) or not re.fullmatch(r"[0-9a-f]{64}", checksum):
        raise ValueError(f"Invalid Herdr {component} SHA-256: {checksum!r}")
    if version == current["version"] and checksum != current["sha256"]:
        raise ValueError(f"Checksum changed for existing Herdr {component} {version}")
    return {"version": version, "sha256": checksum}


def main():
    current = json.loads(PIN.read_text())
    manifests = {component: fetch_manifest(component) for component in ("app", "core")}
    updated = {
        component: release_pin(component, manifest, current[component])
        for component, manifest in manifests.items()
    }
    core_min = manifests["app"]["core_min"]
    if version_key(updated["core"]["version"]) < version_key(core_min):
        raise ValueError(f"Herdr App {updated['app']['version']} requires Core {core_min} or newer")
    if updated != current:
        PIN.write_text(json.dumps(updated, indent=2) + "\n")
    print(f"Herdr: App {updated['app']['version']}, Core {updated['core']['version']}")


if __name__ == "__main__":
    main()
