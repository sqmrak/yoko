#!/usr/bin/env python3
"""assemble universal and sandboxed IPAs from verified Yoko bundles"""

import filecmp
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile


def configure_sandbox(variant, plist):
    info = plistlib.loads(plist.read_bytes())
    rights = {
        "com.apple.developer.web-browser": True,
        "keychain-access-groups": [info["CFBundleIdentifier"]],
    }
    if variant == "filza":
        info["YKInterpreterBuild"] = True
    elif variant == "trollstore":
        info.pop("YKInterpreterBuild", None)
        rights["dynamic-codesigning"] = True
        rights["com.apple.developer.kernel.extended-virtual-addressing"] = True
    else:
        raise ValueError(variant)
    plist.write_bytes(plistlib.dumps(info))
    return rights


def package(variant, root, output, lipo, signer):
    universal = variant in ("filza", "universal")
    sandboxed = variant in ("filza", "trollstore")
    if not universal and not sandboxed:
        raise ValueError(variant)
    source = root / "arm64/Yoko.app"
    other = root / "armv7/Yoko.app"
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as directory:
        stage = Path(directory)
        bundle = stage / "Yoko.app"
        shutil.copytree(source, bundle)
        executable = bundle / "Yoko"
        if universal:
            shutil.copy2(other / "Info.plist", bundle / "Info.plist")
            for name in ("content_shell.pak", "icudtl.dat", "snapshot_blob.bin"):
                if name == "snapshot_blob.bin" and not any((d / name).exists() for d in (source, other)):
                    continue
                if not filecmp.cmp(source / name, other / name, shallow=False):
                    raise ValueError("different engine resources: " + name)
            subprocess.run([lipo, "-create", other / "Yoko", source / "Yoko",
                            "-output", executable], check=True)
        executable.chmod(0o755)
        rights = Path("app/entitlements.plist")
        if sandboxed:
            rights = stage / "entitlements.plist"
            rights.write_bytes(plistlib.dumps(configure_sandbox(variant, bundle / "Info.plist")))
        subprocess.run([signer, "-S" + str(rights), executable], check=True)
        for arch in (("armv7", "arm64") if universal else ("arm64",)):
            binary = executable
            if universal:
                binary = stage / arch
                subprocess.run([lipo, executable, "-thin", arch, "-output", binary], check=True)
            signed = subprocess.check_output([signer, "-e", binary])
            if plistlib.loads(signed) != plistlib.loads(rights.read_bytes()):
                raise ValueError("unexpected signed entitlements for " + arch)
        archive = stage / "Yoko.ipa"
        subprocess.run(["meow", "pack", "--format", "ipa", "--out", archive,
                        "--tree", bundle, "Payload/Yoko.app"], check=True)
        archive.replace(output)


if __name__ == "__main__":
    package(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), *sys.argv[4:])
