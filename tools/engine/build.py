#!/usr/bin/env python3
"""render args.gn for one slice, run GN and Ninja, and collect the artifacts

the GN tree is the patched Chromium under build/engine/chromium. each slice
has its own out directory and its own staging directory. PGO and ordering are
used only when YOKO_PGO=use or YOKO_ORDER=use says so; an existing profile or
order file alone changes nothing.
"""

import argparse
import json
import os
import platform
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402


class BuildError(RuntimeError):
    pass


def sdk_version(path):
    settings = path / "SDKSettings.plist"
    if not settings.is_file():
        raise BuildError("%s has no SDKSettings.plist" % path)
    try:
        with settings.open("rb") as stream:
            data = plistlib.load(stream)
    except Exception as error:
        raise BuildError("%s is not a readable SDK: %s" % (path, error)) from error
    version = data.get("Version")
    if not isinstance(version, str) or not version:
        raise BuildError("%s has no SDK version" % path)
    return version


def sdk_number(version):
    match = re.match(r"^(\d+)(?:\.(\d+))?", version)
    if not match:
        raise BuildError("cannot turn SDK version %r into a number" % version)
    major = int(match.group(1))
    minor = int(match.group(2) or 0)
    return major * 100 + minor * 10


def check_required(engine, slice_name):
    paths = engine.slice(slice_name)
    missing = []
    for name, path in (
        ("clang", engine.clang),
        ("rustc", engine.rustc),
        ("gn", engine.gn),
        ("node", engine.node),
        ("compile SDK", engine.compile_sdk),
        ("%s link SDK" % slice_name, paths.link_sdk),
    ):
        if not path.exists():
            missing.append("%s at %s" % (name, path))
    if slice_name == "armv7":
        crt = paths.crt_dir / "crt1.3.1.o"
        if not crt.is_file():
            missing.append("armv7 crt1.3.1.o at %s" % crt)
    if engine.theos is None:
        missing.append("theos (set YOKO_THEOS)")
    if missing:
        raise BuildError(
            "the engine setup is incomplete: %s; run meow build engine-setup"
            % ", ".join(missing)
        )


def gn_string(value):
    return json.dumps(str(value))


def optional_args(slice_name):
    appended = []
    pgo = os.environ.get("YOKO_PGO", "off").strip().lower()
    if pgo in ("", "off", "0"):
        profile = False
    elif pgo == "use":
        profile = True
        value = os.environ.get("YOKO_PGO_PROFILE_" + slice_name.upper(), os.environ.get("YOKO_PGO_PROFILE"))
        if not value:
            raise BuildError("YOKO_PGO=use needs YOKO_PGO_PROFILE")
        path = Path(value).expanduser()
        if not path.is_file() or path.stat().st_size == 0:
            raise BuildError("YOKO_PGO_PROFILE is not a non-empty file: %s" % path)
        appended.extend(
            [
                "# added by tools/engine/build.py because YOKO_PGO=use",
                "pgo_data_path = %s" % gn_string(path.resolve()),
            ]
        )
    else:
        raise BuildError(
            "YOKO_PGO must be off or use, not %r" % os.environ.get("YOKO_PGO")
        )

    order = os.environ.get("YOKO_ORDER", "off").strip().lower()
    if order in ("", "off", "0"):
        pass
    elif order == "use":
        value = os.environ.get("YOKO_ORDER_FILE_" + slice_name.upper(), os.environ.get("YOKO_ORDER_FILE"))
        if not value:
            raise BuildError("YOKO_ORDER=use needs YOKO_ORDER_FILE")
        path = Path(value).expanduser()
        if not path.is_file() or path.stat().st_size == 0:
            raise BuildError("YOKO_ORDER_FILE is not a non-empty file: %s" % path)
        appended.extend(
            [
                "# added by tools/engine/build.py because YOKO_ORDER=use",
                "yoko_order_file = %s" % gn_string(path.resolve()),
            ]
        )
    else:
        raise BuildError(
            "YOKO_ORDER must be off or use, not %r" % os.environ.get("YOKO_ORDER")
        )

    return appended, profile


def render_args(engine, slice_name):
    template_path = engine.root / "args" / ("ios-%s.gn" % slice_name)
    if not template_path.is_file():
        raise BuildError("%s is missing" % template_path)
    version = sdk_version(engine.compile_sdk)
    paths = engine.slice(slice_name)
    values = {
        "YOKO_SDK": engine.compile_sdk,
        "YOKO_LINK_SDK": paths.link_sdk,
        "YOKO_CRT_DIR": paths.crt_dir,
        "YOKO_THEOS_BIN": engine.theos / "toolchain" / "linux" / "iphone" / "bin",
        "YOKO_THEOS_TOOLCHAIN": engine.theos / "toolchain" / "linux" / "iphone",
        "YOKO_SDK_PLATFORM_PATH": engine.compile_sdk.parent.parent,
        "YOKO_SDK_VERSION": version,
        "YOKO_SDK_BUILD": os.environ.get("YOKO_SDK_BUILD", "0"),
        "YOKO_XCODE_VERSION": os.environ.get("YOKO_XCODE_VERSION", version),
        "YOKO_XCODE_VERSION_INT": os.environ.get(
            "YOKO_XCODE_VERSION_INT", str(sdk_number(version))
        ),
        "YOKO_XCODE_BUILD": os.environ.get("YOKO_XCODE_BUILD", "0"),
        "YOKO_MACHINE_OS_BUILD": os.environ.get("YOKO_MACHINE_OS_BUILD", "0"),
    }
    text = template_path.read_text(encoding="utf-8")
    for key, value in values.items():
        text = text.replace("@%s@" % key, str(value))
    leftovers = sorted(set(re.findall(r"@[A-Z0-9_]+@", text)))
    if leftovers:
        raise BuildError(
            "%s has unrendered placeholders: %s"
            % (template_path, ", ".join(leftovers))
        )
    extra, profile = optional_args(slice_name)
    if profile:
        text = text.replace("chrome_pgo_phase = 0", "chrome_pgo_phase = 2")
        # armv7 cctools reads summary versions through 9, clang 23 writes 13
        if slice_name == "arm64":
            text = text.replace("use_thin_lto = false", "use_thin_lto = true")
    if os.environ.get("YOKO_CLANG_DIR"):
        extra.append("clang_base_path = " + gn_string(engine.clang_dir))
    if os.environ.get("YOKO_RUST_DIR"):
        version = subprocess.check_output([engine.rustc, "-V"], text=True).strip()
        # rustc_version becomes cr_rustc_revision in rustflags. a space there
        # is escaped by gn but split again by the rustc response file, so use
        # the channel and commit hash without whitespace
        match = re.search(r"rustc (\S+) \(([0-9a-f]+)", version)
        revision = (
            "%s-%s" % (match.group(1), match.group(2))
            if match
            else re.sub(r"\s+", "-", version)
        )
        extra.append("rust_sysroot_absolute = " + gn_string(engine.rust_dir.resolve()))
        extra.append("rustc_version = " + gn_string(revision))
        if (engine.rust_dir / "bin" / "bindgen").is_file():
            extra.append("rust_bindgen_root = " + gn_string(engine.rust_dir.resolve()))
    snapshot = os.environ.get("YOKO_V8_SNAPSHOT_TOOLCHAIN")
    if not snapshot and slice_name == "armv7" and platform.machine() == "aarch64":
        snapshot = "//build/toolchain/linux:clang_arm"
    if snapshot:
        extra.append("v8_snapshot_toolchain = " + gn_string(snapshot))
    if extra:
        text = text.rstrip() + "\n\n" + "\n".join(extra) + "\n"
    return text


def armv7_target(rustc):
    command = [rustc, "-Zunstable-options", "--print", "target-spec-json",
               "--target", "armv7s-apple-ios"]
    try:
        spec = json.loads(subprocess.check_output(command, text=True))
    except (subprocess.CalledProcessError, json.JSONDecodeError) as error:
        raise BuildError("cannot read the armv7s iOS target from %s: %s" % (rustc, error)) from error
    if (not isinstance(spec, dict) or spec.get("arch") != "arm" or
            spec.get("os") != "ios" or str(spec.get("target-pointer-width")) != "32" or
            not spec.get("data-layout")):
        raise BuildError("%s returned an invalid armv7s iOS target" % rustc)

    # armv7s permits integer division and VFPv4, both absent on early armv7
    spec["llvm-target"] = "armv7-apple-ios"
    spec["cpu"] = "cortex-a8"
    spec["features"] = "+v7,+vfp3,+neon"
    spec["has-thread-local"] = False
    spec.pop("metadata", None)
    return json.dumps(spec, indent=2, sort_keys=True) + "\n"


def write_args(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_file() and path.read_text(encoding="utf-8") == text:
        return False
    temporary = path.with_name(path.name + ".partial")
    temporary.write_text(text, encoding="utf-8")
    temporary.replace(path)
    return True


def run(argv, cwd, env=None, log=None):
    print("yoko: %s" % " ".join(str(part) for part in argv), flush=True)
    if log is None:
        result = subprocess.run(argv, cwd=cwd, env=env)
    else:
        print("yoko: %s" % log, flush=True)
        if log.is_file():
            log.replace(log.with_suffix(".previous.log"))
        with log.open("wb") as stream:
            result = subprocess.run(argv, cwd=cwd, env=env, stdout=stream, stderr=subprocess.STDOUT)
    if result.returncode in (-2, 130):
        raise KeyboardInterrupt
    if result.returncode != 0:
        detail = ", see %s" % log if log else ""
        raise BuildError("%s failed with status %d%s" % (argv[0], result.returncode, detail))


def ninja_env(engine):
    env = os.environ.copy()
    node = getattr(engine, "node", None)
    if node is not None and Path(node).is_file():
        # the iOS node wrapper in the patch series reads this path instead of
        # assuming a linux-x64 binary in the Chromium tree
        env["YOKO_NODE"] = str(node)
    env.setdefault("PYTHONDONTWRITEBYTECODE", "1")
    # Blink's binding generators are memory heavy; three at once is kinder to
    # the host than one per processor
    env.setdefault("PYTHON_CPU_COUNT", str(min(engine.jobs, 3)))
    return env


def collect(engine, out_dir, slice_name, web):
    binary = "libyoko.dylib" if web else "Yoko"
    required = {
        binary: out_dir / binary,
        "content_shell.pak": out_dir / "content_shell.pak",
        "icudtl.dat": out_dir / "icudtl.dat",
    }
    missing = [name for name, path in required.items() if not path.is_file()]
    if missing:
        raise BuildError(
            "the build did not produce %s in %s" % (", ".join(missing), out_dir)
        )
    target = engine.root / "build/lib/web" / slice_name if web else engine.artifacts / slice_name
    if target.exists():
        shutil.rmtree(target)
    target.mkdir(parents=True, exist_ok=True)
    for name, path in required.items():
        shutil.copy2(path, target / name)
    optional = out_dir / "snapshot_blob.bin"
    if optional.is_file():
        shutil.copy2(optional, target / optional.name)
    if web:
        shutil.copy2(engine.root / "engine/yoko_ios/YKWebView.h", target)
    (target / binary).chmod(0o755)
    print("yoko: %s artifacts are in %s" % (slice_name, target), flush=True)


def build_slice(engine, slice_name, args):
    target = "yoko_ios:engine" if args.engines else "yoko_ios:yoko"
    if args.web:
        target = "yoko_ios:yoko_web"
    check_required(engine, slice_name)

    out_dir = engine.src / "out" / ("yoko-%s" % slice_name)
    out_rel = out_dir.relative_to(engine.src)
    text = render_args(engine, slice_name)

    if args.dry_run:
        print(text)
        print("yoko: would write %s" % (out_dir / "args.gn"))
        print(
            "yoko: would run %s gen %s --root-target=//yoko_ios:yoko "
            "--root-pattern=//yoko_ios:*"
            % (engine.gn, out_rel)
        )
        if not args.gen_only:
            print(
                "yoko: would run ninja -C %s -j %d %s"
                % (out_rel, engine.jobs, target)
            )
        return

    if slice_name == "armv7":
        write_args(engine.src / "build/rust/armv7-apple-ios.json", armv7_target(engine.rustc))
    changed = write_args(out_dir / "args.gn", text)
    if changed:
        print("yoko: wrote %s" % (out_dir / "args.gn"))
    # ninja regenerates its graph when a tracked BUILD.gn or gni changes
    # a failed gn gen can leave the old ninja graph beside the new args
    pending = out_dir / ".yoko-gn-pending"
    if changed or args.gen_only or pending.exists() or not (out_dir / "build.ninja").is_file():
        pending.touch()
        run(
            [
                engine.gn,
                "gen",
                str(out_rel),
                "--root-target=//yoko_ios:yoko",
                "--root-pattern=//yoko_ios:*",
            ],
            cwd=engine.src,
            log=engine.work / ("gn-%s.log" % slice_name),
        )
        pending.unlink()
    if args.gen_only:
        return

    ninja = os.environ.get("YOKO_NINJA")
    if not ninja:
        found = shutil.which("ninja")
        if not found:
            raise BuildError("ninja is not on PATH; set YOKO_NINJA")
        ninja = found
    command = [ninja, "-C", str(out_rel), "-j", str(engine.jobs), target]
    if args.check:
        command.append("-n")
    # meow buffers step output until the command exits
    prefix = "engine" if args.engines else "link"
    if args.web:
        prefix = "web"
    if args.check:
        prefix = "plan"
    log = engine.work / ("%s-%s.log" % (prefix, slice_name))
    run(command, cwd=engine.src, env=ninja_env(engine), log=log)
    if not args.engines:
        collect(engine, out_dir, slice_name, args.web)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--slice", choices=("armv7", "arm64"))
    target.add_argument("--engines", action="store_true", help="warm both Chromium builds")
    parser.add_argument(
        "--dry-run", action="store_true", help="print the commands, changes nothing"
    )
    parser.add_argument(
        "--gen-only", action="store_true", help="write args.gn and run gn only"
    )
    parser.add_argument("--check", action="store_true", help="plan both engine builds with ninja -n")
    parser.add_argument("--web", action="store_true", help="link the embedded web view")
    args = parser.parse_args()
    if args.web and not args.slice:
        parser.error("--web requires --slice")
    if args.check and (not args.engines or args.dry_run or args.gen_only):
        parser.error("--check requires --engines without --dry-run or --gen-only")
    engine = common.layout()
    if not args.engines:
        build_slice(engine, args.slice, args)
        return

    failed = []
    for name in ("arm64", "armv7"):
        print("yoko: Chromium %s" % name, flush=True)
        try:
            build_slice(engine, name, args)
        except (BuildError, OSError, ValueError) as error:
            print("yoko: %s: %s" % (name, error), file=sys.stderr)
            failed.append(name)
    if failed:
        raise BuildError("Chromium build failed for " + ", ".join(failed))


if __name__ == "__main__":
    try:
        main()
    except (BuildError, OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
