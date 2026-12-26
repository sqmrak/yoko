#!/usr/bin/env python3
"""prepare a PGO profile for one slice from the Chromium release profiles

the tree's Linux profile has 64-bit C++ names. the 32-bit ARM slice adds the
Android 32-bit profile named by the same Chromium release. both are merged by
the compiler's llvm-profdata. the result is an input to build.py's explicit
YOKO_PGO=use path; no file beside the tree changes a build by itself.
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
    if not value:
        raise PgoError("%s is empty" % path)
    return value


def download(url, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    partial = destination.with_name(destination.name + ".partial")
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "yoko-pgo"})
        with urllib.request.urlopen(request, timeout=180) as response:
            with partial.open("wb") as output:
                shutil.copyfileobj(response, output, 1024 * 1024)
        if partial.stat().st_size == 0:
            raise PgoError("downloaded profile is empty: %s" % url)
        partial.replace(destination)
    except Exception:
        partial.unlink(missing_ok=True)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--slice", choices=("armv7", "arm64"), required=True)
    parser.add_argument("--out", help="output .profdata; default pgo/<slice>.profdata")
    parser.add_argument("--linux-only", action="store_true",
                        help="do not add the Android profile on armv7")
    args = parser.parse_args()

    engine = common.layout()
    if not engine.src.is_dir():
        raise PgoError("%s is missing; run engine-fetch first" % engine.src)
    tool = profdata(engine)
    out = Path(args.out).expanduser() if args.out else engine.root / "pgo" / ("%s.profdata" % args.slice)
    out.parent.mkdir(parents=True, exist_ok=True)

    linux_name = profile_name(engine, "linux.pgo.txt")
    linux = engine.src / "chrome" / "build" / "pgo_profiles" / linux_name
    if not linux.is_file():
        raise PgoError("%s is missing" % linux)

    inputs = [linux]
    if args.slice == "armv7" and not args.linux_only:
        android_name = profile_name(engine, "android-arm32.pgo.txt")
        cache = engine.work / "pgo-cache" / android_name
        if not cache.is_file():
            url = "https://storage.googleapis.com/chromium-optimization-profiles/pgo_profiles/" + android_name
            print("yoko: downloading %s" % android_name, flush=True)
            download(url, cache)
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
