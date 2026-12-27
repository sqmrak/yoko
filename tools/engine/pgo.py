#!/usr/bin/env python3
"""prepare a PGO profile for one slice from the Chromium release profiles

arm64 uses the mac arm profile. armv7 combines Linux and Android arm32.
"""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import urllib.request

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402


class PgoError(RuntimeError):
    pass


def profdata(engine):
    value = os.environ.get("YOKO_LLVM_PROFDATA")
    if value:
        path = Path(value).expanduser()
        if not path.is_file():
            raise PgoError("YOKO_LLVM_PROFDATA is not a file: %s" % path)
        return path
    candidate = engine.clang_dir / "bin" / "llvm-profdata"
    if candidate.is_file():
        return candidate
    found = shutil.which("llvm-profdata")
    if found:
        return Path(found)
    raise PgoError("llvm-profdata is missing; set YOKO_LLVM_PROFDATA")


def profile_name(engine, name_file):
    path = engine.src / "chrome" / "build" / name_file
    if not path.is_file():
        raise PgoError("%s is missing" % path)
    value = path.read_text(encoding="utf-8").strip()
    if Path(value).name != value or not value.endswith(".profdata"):
        raise PgoError("invalid profile name in %s" % path)
    return value


# these digests belong to the profiles named by the pinned Chromium source
PROFILE_SHA256 = {
    "armv7": "4ca255b3fb6d94252d2fa3c9341dcd6df9d1bec6d4eefa8218cd57eb5de7d2e2",
    "arm64": "08d054254c40f1728ad74db8044f6d49a20fa059c5a9b17ba330c003baea1b1d",
}


def verify(path, arch):
    if common.sha256_file(path) != PROFILE_SHA256[arch]:
        raise PgoError("profile sha256 mismatch: %s" % path)


def download(url, destination, arch):
    destination.parent.mkdir(parents=True, exist_ok=True)
    partial = destination.with_name(destination.name + ".partial")
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "yoko-pgo"})
        with urllib.request.urlopen(request, timeout=180) as response:
            with partial.open("wb") as output:
                shutil.copyfileobj(response, output, 1024 * 1024)
        verify(partial, arch)
        partial.replace(destination)
    except Exception:
        partial.unlink(missing_ok=True)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--slice", choices=("armv7", "arm64"), required=True)
    parser.add_argument("--out", help="output .profdata; default pgo/<slice>.profdata")
    parser.add_argument("--linux-only", action="store_true",
                        help="use only the bundled Linux profile")
    args = parser.parse_args()

    engine = common.layout()
    if not engine.src.is_dir():
        raise PgoError("%s is missing; run engine-fetch first" % engine.src)
    tool = profdata(engine)
    out = Path(args.out).expanduser() if args.out else engine.root / "pgo" / ("%s.profdata" % args.slice)
    out.parent.mkdir(parents=True, exist_ok=True)

    inputs = []
    if args.linux_only or args.slice == "armv7":
        linux = engine.src / "chrome" / "build" / "pgo_profiles" / profile_name(engine, "linux.pgo.txt")
        if not linux.is_file():
            raise PgoError("%s is missing" % linux)
        inputs.append(linux)
    if not args.linux_only:
        name = profile_name(engine, "android-arm32.pgo.txt" if args.slice == "armv7" else "mac-arm.pgo.txt")
        cache = engine.work / "pgo-cache" / name
        if cache.is_file():
            verify(cache, args.slice)
        else:
            url = "https://storage.googleapis.com/chromium-optimization-profiles/pgo_profiles/" + name
            print("yoko: downloading %s" % name, flush=True)
            download(url, cache, args.slice)
        inputs.append(cache)

    temporary = out.with_name(out.name + ".partial")
    command = [str(tool), "merge", "--output=" + str(temporary)]
    command += [str(path) for path in inputs]
    subprocess.run(command, check=True)
    temporary.replace(out)
    print("yoko: wrote %s" % out, flush=True)


if __name__ == "__main__":
    try:
        main()
    except (PgoError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
