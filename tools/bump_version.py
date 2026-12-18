#!/usr/bin/env python3
"""Bump the game version everywhere it is written: project.godot and both Android export presets.

Usage:
    python3 tools/bump_version.py            # patch: 1.0.6 -> 1.0.7
    python3 tools/bump_version.py minor      # 1.0.7 -> 1.1.0
    python3 tools/bump_version.py major      # 1.1.0 -> 2.0.0

Version name comes from config/version in project.godot.
Version code is one number per APK, because Android needs a higher code on every upload and each
ABI needs its own code:
    base = major * 10000 + minor * 100 + patch
    32-bit APK (armeabi-v7a) = base * 10 + 1
    64-bit APK (arm64-v8a)   = base * 10 + 2
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT_FILE = ROOT / "project.godot"
PRESETS_FILE = ROOT / "export_presets.cfg"
VERSION_RE = re.compile(r'^config/version="(\d+)\.(\d+)\.(\d+)"', re.M)


def read_version(text: str) -> tuple[int, int, int]:
    m = VERSION_RE.search(text)
    if not m:
        sys.exit('config/version="x.y.z" not found in project.godot')
    return int(m[1]), int(m[2]), int(m[3])


def bump(version: tuple[int, int, int], part: str) -> tuple[int, int, int]:
    major, minor, patch = version
    if part == "major":
        return major + 1, 0, 0
    if part == "minor":
        return major, minor + 1, 0
    return major, minor, patch + 1


def write_presets(text: str, version_name: str, base: int) -> str:
    # First pass: which preset index is which platform/name.
    names: dict[str, str] = {}
    current = None
    for line in text.splitlines():
        m = re.match(r"^\[preset\.(\d+)\]$", line)
        if m:
            current = m[1]
            continue
        m = re.match(r'^name="(.*)"$', line)
        if m and current is not None and current not in names:
            names[current] = m[1]

    # Second pass: replace version/name and version/code in the Android option sections.
    out: list[str] = []
    options_of = None
    for line in text.splitlines():
        m = re.match(r"^\[preset\.(\d+)\.options\]$", line)
        if m:
            options_of = m[1]
        elif line.startswith("["):
            options_of = None
        is_android = options_of is not None and names.get(options_of, "").startswith("Android")
        if is_android and (line.startswith("version/code=") or line.startswith("version/name=")):
            continue
        out.append(line)
        if is_android and line.startswith("package/name="):
            abi_digit = 2 if "64" in names[options_of] else 1
            out.append(f"version/code={base * 10 + abi_digit}")
            out.append(f'version/name="{version_name}"')
    return "\n".join(out) + "\n"


def main() -> None:
    part = sys.argv[1] if len(sys.argv) > 1 else "patch"
    if part not in ("major", "minor", "patch"):
        sys.exit("usage: bump_version.py [major|minor|patch]")

    godot_text = GODOT_FILE.read_text(encoding="utf-8")
    new = bump(read_version(godot_text), part)
    version_name = "%d.%d.%d" % new
    base = new[0] * 10000 + new[1] * 100 + new[2]

    GODOT_FILE.write_text(VERSION_RE.sub(f'config/version="{version_name}"', godot_text, count=1), encoding="utf-8")
    PRESETS_FILE.write_text(write_presets(PRESETS_FILE.read_text(encoding="utf-8"), version_name, base), encoding="utf-8")
    print(f"version {version_name}  (32-bit code {base * 10 + 1}, 64-bit code {base * 10 + 2})")


if __name__ == "__main__":
    main()
