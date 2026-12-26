#!/usr/bin/env python3
"""check the patch manifest against patches/ios in order and by hash"""

import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "engine"))
import common  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", help="patch manifest")
    parser.add_argument("--patches", help="patch directory")
    args = parser.parse_args()
    manifest = (
        Path(args.manifest).resolve()
        if args.manifest
        else common.ROOT / "patches" / "ios" / "manifest.txt"
    )
    patches = (
        Path(args.patches).resolve()
        if args.patches
        else common.ROOT / "patches" / "ios"
    )
    entries = common.read_patch_manifest(manifest, patches)
    for name, _path, digest in entries:
        print("%s  %s" % (digest[:12], name))
    print("%d patches in manifest" % len(entries))


if __name__ == "__main__":
    try:
        main()
    except ValueError as error:
        raise SystemExit("yoko: %s" % error) from error
