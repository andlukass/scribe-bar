"""Generate and round-trip Sparkle patches from published universal disk images."""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

REPO = "andlukass/scribe-bar"
DMG = "Scribe-Bar-Universal.dmg"
FIRST = (2, 0, 2)


def number(version):
    return tuple(map(int, version.split(".")))


def previous(releases, target):
    candidates = {}
    for release in releases:
        if release["draft"] or release["prerelease"]:
            continue
        tag = release["tag_name"]
        if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
            continue
        version = tag[1:]
        if FIRST <= number(version) < number(target):
            for asset in release["assets"]:
                if asset["name"] == DMG and asset["state"] == "uploaded":
                    candidates[version] = asset["digest"]
    return [(v, candidates[v]) for v in sorted(candidates, key=number, reverse=True)[:5]]


def digest(path):
    sha = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            sha.update(chunk)
    return "sha256:" + sha.hexdigest()


def contents(root):
    # Compare symlink destinations without following framework aliases.
    return {path.relative_to(root): (os.readlink(path) if path.is_symlink()
                                     else digest(path) if path.is_file() else None)
            for path in root.rglob("*")}


def source_image(version, expected, work):
    for image in Path("dist").glob(f"{version}*/{DMG}"):
        if digest(image) == expected:
            return image
    subprocess.run(["gh", "release", "download", "v" + version, "-R", REPO,
                    "--pattern", DMG, "--dir", work], check=True)
    image = work / DMG
    if digest(image) != expected:
        raise ValueError(f"GitHub digest mismatch for {version}")
    return image


@contextmanager
def mounted(image, version, mount):
    mount.mkdir()
    subprocess.run(["hdiutil", "attach", "-readonly", "-nobrowse", "-quiet",
                    "-mountpoint", mount, image], check=True)
    try:
        app = mount / "Scribe Bar.app"
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        if info["CFBundleIdentifier"] != "local.scribebar.mac" or info["CFBundleVersion"] != version:
            raise ValueError(f"Unexpected application in {image}")
        subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
        yield app
    finally:
        subprocess.run(["hdiutil", "detach", "-quiet", mount], check=True)


def build(out, tool):
    target = Path("VERSION").read_text().strip()
    releases = json.loads(subprocess.check_output(
        ["gh", "api", f"repos/{REPO}/releases?per_page=100"]))
    with tempfile.TemporaryDirectory() as tmp, mounted(out / DMG, target, Path(tmp) / "new") as new:
        for version, expected in previous(releases, target):
            print(f"Testing delta {version} -> {target}", flush=True)
            with tempfile.TemporaryDirectory(dir=out) as folder:
                work = Path(folder)
                image = source_image(version, expected, work)
                patch = work / f"Scribe-Bar-{version}-{target}.delta"
                rebuilt = work / "Scribe Bar.app"
                with mounted(image, version, work / "old") as old:
                    subprocess.run([tool, "create", "--version", "4", old, new, patch], check=True)
                    if patch.stat().st_size >= (out / DMG).stat().st_size:
                        print("Using the smaller full image instead.")
                        continue
                    subprocess.run([tool, "apply", old, rebuilt, patch], check=True)
                    subprocess.run(["codesign", "--verify", "--deep", "--strict", rebuilt], check=True)
                    if contents(new) != contents(rebuilt):
                        raise ValueError(f"Rebuilt app differs from {target} for source {version}")
                patch.replace(out / patch.name)


if __name__ == "__main__":
    build(Path(sys.argv[1]), Path(sys.argv[2]))
