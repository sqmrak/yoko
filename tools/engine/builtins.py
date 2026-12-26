#!/usr/bin/env python3
"""build libclang_rt.ios.a from compiler-rt's builtins at the clang revision

Chromium's Linux clang package has no Darwin runtime, but every Apple link
names libclang_rt.ios.a. The archive holds the generic builtins for armv7 and
arm64, including the emulated TLS entry point and the availability helper an
iOS 5 libSystem lacks.
"""

import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402

DEFINE = "#define EMUTLS_SKIP_DESTRUCTOR_ROUNDS 0"
WAITING = "#define EMUTLS_SKIP_DESTRUCTOR_ROUNDS 3"
SKIP = {
    "gcc_personality_v0",
    "enable_execute_stack",
    "eprintf",
    "cpu_model",
}
ARCHES = (
    ("armv7", "armv7-apple-ios5.0", ["-mthumb"]),
    ("arm64", "arm64-apple-ios7.0", []),
)


class BuiltinsError(RuntimeError):
    pass


def run(argv, cwd=None, capture=False):
    result = subprocess.run(
        [str(part) for part in argv],
        cwd=cwd,
        text=True,
        capture_output=capture,
    )
    if result.returncode != 0:
        detail = ""
        if capture:
            detail = (result.stderr or result.stdout or "").strip()
        raise BuiltinsError(
            "%s failed%s" % (" ".join(str(part) for part in argv),
                              (": " + detail) if detail else "")
        )
    return result


def command_output(argv):
    result = run(argv, capture=True)
    return result.stdout.strip()


def llvm_revision(clang):
    text = command_output([clang, "--version"])
    match = re.search(r"llvm-project ([0-9a-f]{40})", text)
    if match:
        return match.group(1)
    value = os.environ.get("YOKO_LLVM_REV")
    if value and re.fullmatch(r"[0-9a-f]{40}", value):
        return value
    raise BuiltinsError(
        "cannot read the llvm-project revision from %s; set YOKO_LLVM_REV"
        % clang
    )


def resource_dir(clang):
    return Path(command_output([clang, "-print-resource-dir"]))


def fetch_sources(destination, revision, jobs):
    marker = destination / ".yoko-rev"
    same_revision = marker.is_file() and marker.read_text(encoding="utf-8").strip() == revision
    if same_revision and (destination / "int_lib.h").is_file():
        return
    if destination.exists() and not marker.is_file():
        if os.environ.get("YOKO_COMPILER_RT_DIR"):
            return
        raise BuiltinsError(
            "%s exists without .yoko-rev; remove it or set "
            "YOKO_COMPILER_RT_DIR" % destination
        )
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".builtins-src-", dir=destination.parent))
    try:
        api = (
            "https://api.github.com/repos/llvm/llvm-project/contents/"
            "compiler-rt/lib/builtins?ref=%s" % revision
        )
        request = urllib.request.Request(api, headers={"User-Agent": "yoko-builtins"})
        token = os.environ.get("GITHUB_TOKEN")
        if token:
            request.add_header("Authorization", "Bearer %s" % token)
        with urllib.request.urlopen(request, timeout=120) as response:
            listing = json.load(response)
        names = sorted(
            entry["name"]
            for entry in listing
            if entry.get("type") == "file"
            and entry.get("name", "").endswith((".c", ".h", ".inc"))
        )
        if not names:
            raise BuiltinsError("GitHub returned no compiler-rt builtins")
        print(
            "yoko: downloading %d compiler-rt builtins at %s"
            % (len(names), revision[:12]),
            flush=True,
        )

        def fetch(name):
            if same_revision and (destination / name).is_file():
                shutil.copyfile(destination / name, temporary / name)
                return
            url = (
                "https://raw.githubusercontent.com/llvm/llvm-project/%s/"
                "compiler-rt/lib/builtins/%s"
                % (revision, urllib.parse.quote(name))
            )
            request = urllib.request.Request(
                url, headers={"User-Agent": "yoko-builtins"}
            )
            if token:
                request.add_header("Authorization", "Bearer %s" % token)
            with urllib.request.urlopen(request, timeout=120) as response:
                data = response.read()
            (temporary / name).write_bytes(data)

        with concurrent.futures.ThreadPoolExecutor(
            max_workers=min(jobs, 8)
        ) as pool:
            list(pool.map(fetch, names))
        (temporary / ".yoko-rev").write_text(revision + "\n", encoding="utf-8")
        if destination.exists():
            shutil.rmtree(destination)
        temporary.rename(destination)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def prepare_emutls(source, destination):
    text = source.read_text(encoding="utf-8")
    if DEFINE not in text:
        raise BuiltinsError(
            "emutls.c has no EMUTLS_SKIP_DESTRUCTOR_ROUNDS definition"
        )
    # thread_local destructors run from a later pthread key on Darwin; letting
    # emutls wait three rounds keeps their objects alive until the last round
    destination.write_text(text.replace(DEFINE, WAITING, 1), encoding="utf-8")


def archive_key(engine, revision):
    return {
        "revision": revision,
        "headers": True,
        "clang": str(engine.clang),
        "sdk": str(engine.compile_sdk),
        "arches": [name for name, _, _ in ARCHES],
    }


def build_archive(engine, layout, revision, jobs):
    clang = engine.clang
    if not clang.is_file():
        raise BuiltinsError("%s is missing; run tools/engine/setup.py" % clang)
    if not engine.compile_sdk.is_dir():
        raise BuiltinsError("%s is missing; run tools/engine/setup.py" % engine.compile_sdk)
    if engine.builtins_archive is not None:
        archive = engine.builtins_archive
    else:
        archive = resource_dir(clang) / "lib" / "darwin" / "libclang_rt.ios.a"
    state_path = engine.work / "builtins-state.json"
    key = archive_key(engine, revision)
    if state_path.is_file() and archive.is_file():
        try:
            state = json.loads(state_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            state = {}
        if state.get("key") == key:
            print("yoko: %s is up to date" % archive)
            return

    build = engine.work / "builtins-build"
    shutil.rmtree(build, ignore_errors=True)
    build.mkdir(parents=True, exist_ok=True)
    source = layout.compiler_rt
    if not source.is_dir():
        raise BuiltinsError("%s is missing" % source)
    special = build / "emutls.c"
    prepare_emutls(source / "emutls.c", special)

    objects = {}
    skipped = {}
    compiler = engine.clang
    ar = engine.llvm_ar if engine.llvm_ar.is_file() else None
    if ar is None:
        found = shutil.which("llvm-ar") or shutil.which("ar")
        if found is None:
            raise BuiltinsError("no llvm-ar or ar on the host")
        ar = Path(found)
    for arch, target, extra in ARCHES:
        outdir = build / arch
        outdir.mkdir(parents=True, exist_ok=True)

        def compile_one(name):
            src = special if name == "emutls.c" else source / name
            obj = outdir / (name + ".o")
            argv = [
                compiler,
                "-target",
                target,
                *extra,
                "-isysroot",
                str(engine.compile_sdk),
                "-O2",
                "-fPIC",
                "-fno-builtin",
                "-fvisibility=hidden",
                "-DVISIBILITY_HIDDEN",
                "-I",
                str(source),
                "-c",
                str(src),
                "-o",
                str(obj),
            ]
            result = subprocess.run(
                [str(part) for part in argv],
                text=True,
                capture_output=True,
            )
            if result.returncode != 0:
                try:
                    obj.unlink()
                except OSError:
                    pass
                return name, False, (result.stderr or "").strip()
            return name, True, ""

        names = sorted(
            name
            for name in (entry.name for entry in source.glob("*.c"))
            if Path(name).stem not in SKIP
        )
        built = 0
        failed = []
        with concurrent.futures.ThreadPoolExecutor(
            max_workers=min(jobs, 8)
        ) as pool:
            for name, ok, detail in pool.map(compile_one, names):
                if ok:
                    built += 1
                else:
                    if name in ("atomic.c", "emutls.c", "os_version_check.c"):
                        raise BuiltinsError("%s %s: %s" % (arch, name, detail))
                    failed.append(name)
        skipped[arch] = failed
        archives = sorted(outdir.glob("*.o"))
        if not archives:
            raise BuiltinsError("no builtins compiled for %s" % arch)
        archive_slice = build / ("libclang_rt.ios-%s.a" % arch)
        run([ar, "rcs", archive_slice, *archives])
        objects[arch] = archive_slice
        print(
            "yoko: %s: %d builtins, %d left out%s"
            % (
                arch,
                built,
                len(failed),
                (": " + ", ".join(sorted(failed))) if failed else "",
            ),
            flush=True,
        )

    lipo = engine.lipo
    if lipo is None:
        raise BuiltinsError("no lipo to join the builtins slices")
    archive.parent.mkdir(parents=True, exist_ok=True)
    run(
        [
            lipo,
            "-create",
            objects["armv7"],
            objects["arm64"],
            "-output",
            archive,
        ]
    )
    info = command_output([lipo, "-info", archive])
    if "armv7" not in info or "arm64" not in info:
        raise BuiltinsError("%s is not a two-slice archive: %s" % (archive, info))
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(
        json.dumps({"key": key, "skipped": skipped}, indent=2) + "\n",
        encoding="utf-8",
    )
    print("yoko: wrote %s" % archive, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run", action="store_true", help="print the decisions only"
    )
    args = parser.parse_args()

    engine = common.layout()
    layout = engine
    clang = engine.clang
    if not clang.is_file():
        raise BuiltinsError("%s is missing; run tools/engine/setup.py" % clang)
    revision = llvm_revision(clang)
    archive = engine.builtins_archive
    if archive is None:
        archive = resource_dir(clang) / "lib" / "darwin" / "libclang_rt.ios.a"
    state_path = engine.work / "builtins-state.json"
    key = archive_key(engine, revision)
    up_to_date = False
    if archive.is_file() and state_path.is_file():
        try:
            up_to_date = json.loads(state_path.read_text()).get("key") == key
        except json.JSONDecodeError:
            up_to_date = False
    if args.dry_run:
        if not layout.compiler_rt.is_dir():
            print("yoko: would fetch compiler-rt builtins at %s" % revision)
        if not up_to_date:
            print("yoko: would build %s for armv7 and arm64" % archive)
        else:
            print("yoko: %s is up to date" % archive)
        return
    if not os.environ.get("YOKO_COMPILER_RT_DIR"):
        fetch_sources(layout.compiler_rt, revision, engine.jobs)
    build_archive(engine, layout, revision, engine.jobs)


if __name__ == "__main__":
    try:
        main()
    except (BuiltinsError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
