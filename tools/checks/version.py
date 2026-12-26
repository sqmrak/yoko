#!/usr/bin/env python3
"""check the app version against the debian control files and the bundle id"""

import argparse
from pathlib import Path
import plistlib
import sys

ROOT = Path(__file__).resolve().parents[2]
BUNDLE_ID = "com.sqmrak.yoko"


class VersionError(RuntimeError):
    pass


def field_of(path, key):
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#") or ":" not in line:
            continue
        name, value = line.split(":", 1)
        if name.strip() == key:
            return value.strip()
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", help="project root; default is the directory above tools")
    args = parser.parse_args()
    root = Path(args.root).resolve() if args.root else ROOT

    info_path = root / "app" / "Info.plist"
    if not info_path.is_file():
        raise VersionError("%s is missing" % info_path)
    try:
        with info_path.open("rb") as stream:
            info = plistlib.load(stream)
    except Exception as error:
        raise VersionError("%s is not a readable plist: %s" % (info_path, error)) from error

    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise VersionError(
            "%s: CFBundleIdentifier is %r, expected %r"
            % (info_path, info.get("CFBundleIdentifier"), BUNDLE_ID)
        )
    if info.get("CFBundleExecutable") != "Yoko":
        raise VersionError(
            "%s: CFBundleExecutable is %r, expected Yoko"
            % (info_path, info.get("CFBundleExecutable"))
        )
    version = info.get("CFBundleShortVersionString")
    if not isinstance(version, str) or not version:
        raise VersionError("%s has no CFBundleShortVersionString" % info_path)
    build = info.get("CFBundleVersion")
    if not isinstance(build, str) or not build:
        raise VersionError("%s has no CFBundleVersion" % info_path)

    controls = sorted(
        path
        for path in (root / "packaging" / "DEBIAN").glob("control*")
        if path.is_file()
    )
    if not controls:
        raise VersionError("%s has no control files" % (root / "packaging" / "DEBIAN"))
    for path in controls:
        control_version = field_of(path, "Version")
        if control_version is None:
            raise VersionError("%s has no Version field" % path)
        if control_version != version:
            raise VersionError(
                "%s says %s, %s says %s"
                % (path, control_version, info_path, version)
            )
        if not field_of(path, "Package"):
            raise VersionError("%s has no Package field" % path)
        print("%s: %s" % (path.relative_to(root), control_version))
    print("%s: %s (build %s)" % (info_path.relative_to(root), version, build))


if __name__ == "__main__":
    try:
        main()
    except VersionError as error:
        raise SystemExit("yoko: %s" % error) from error
