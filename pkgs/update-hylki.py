#!/usr/bin/env python3
"""Pin the official stable Hylki x86-64 DEB using GitHub's asset digest."""

import json
import os
from pathlib import Path
import re
from urllib.request import Request, urlopen


REPOSITORY = "hyprlab/hylki"
PIN = Path(__file__).with_name("hylki") / "release.json"


def version_key(version):
    return tuple(map(int, version.split(".")))


def release_pin(release, current):
    tag = release["tag_name"]
    if release["draft"] or release["prerelease"] or not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError(f"Not a stable Hylki release: {tag!r}")
    version = tag[1:]
    if version_key(version) < version_key(current["version"]):
        raise ValueError(f"Refusing to downgrade Hylki to {version}")
    filename = f"hylki_{version}-1_amd64.deb"
    matches = [asset for asset in release["assets"] if asset["name"] == filename]
    if len(matches) != 1 or matches[0]["browser_download_url"] != f"https://github.com/{REPOSITORY}/releases/download/{tag}/{filename}":
        raise ValueError(f"Expected exactly one official Hylki asset named {filename}")
    digest = matches[0].get("digest")
    if not isinstance(digest, str) or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        raise ValueError(f"Missing or invalid GitHub SHA-256 for {filename}")
    checksum = digest.removeprefix("sha256:")
    if version == current["version"] and checksum != current["sha256"]:
        raise ValueError(f"Checksum changed for existing Hylki {version}")
    return {"version": version, "sha256": checksum}


def main():
    current = json.loads(PIN.read_text())
    request = Request(
        f"https://api.github.com/repos/{REPOSITORY}/releases/latest",
        headers={"Accept": "application/vnd.github+json", "User-Agent": "nix-hylki-release-updater"},
    )
    if token := os.environ.get("GH_TOKEN"):
        request.add_unredirected_header("Authorization", f"Bearer {token}")
    with urlopen(request, timeout=60) as response:
        updated = release_pin(json.load(response), current)
    if updated != current:
        PIN.write_text(json.dumps(updated, indent=2) + "\n")
    print(f"Hylki: {updated['version']}")


if __name__ == "__main__":
    main()
