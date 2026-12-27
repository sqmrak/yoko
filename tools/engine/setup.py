#!/usr/bin/env python3
"""fetch and prepare the host tools and SDKs Chromium needs for an iOS build

the work tree comes from tools/engine/fetch.py. this step adds Chromium's
Linux clang, Rust, GN and node, the Debian sysroots for host tools, the
compile SDK, a link SDK per slice from the installed theos SDKs and the crt
object an iOS 5 armv7 executable starts from. every path has a YOKO_* override.
"""

import argparse
import base64
import hashlib
import json
import os
import platform
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402

COMPILE_SDK_GIT = "https://github.com/xybp888/iOS-SDKs.git"
COMPILE_SDK_REV = "e006ed40fc54e646622695c057bf430cc4babd57"
GN_URL = (
    "https://chrome-infra-packages.appspot.com/dl/gn/gn/linux-amd64/+/"
    "git_revision:%s"
)


class SetupError(RuntimeError):
    pass


def run(argv, cwd=None, env=None, capture=False):
    result = subprocess.run(
        [str(part) for part in argv],
        cwd=cwd,
        env=env,
        text=True,
        capture_output=capture,
    )
    if result.returncode != 0:
        detail = ""
        if capture:
            detail = (result.stderr or result.stdout or "").strip()
        raise SetupError(
            "%s failed%s"
            % (" ".join(str(part) for part in argv), (": " + detail) if detail else "")
        )
    return result


def output(argv, cwd=None):
    return run(argv, cwd=cwd, capture=True).stdout.strip()


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while True:
            chunk = stream.read(1024 * 1024)
            if not chunk:
                return digest.hexdigest()
            digest.update(chunk)


def deps_gn_revision(tree):
    text = (tree / "DEPS").read_text(encoding="utf-8")
    match = re.search(
        r"'gn_version':\s*'git_revision:([0-9a-f]{40})'", text
    )
    if not match:
        raise SetupError("DEPS has no gn_version")
    return match.group(1)


def deps_node(tree):
    text = (tree / "DEPS").read_text(encoding="utf-8")
    match = re.search(
        r"'src/third_party/node/linux':\s*\{(.*?)\n  \},", text, re.S
    )
    if not match:
        raise SetupError("DEPS has no node/linux entry")
    body = match.group(1)
    obj = re.search(r"'object_name':\s*'([0-9a-f]+)'", body)
    digest = re.search(r"'sha256sum':\s*'([0-9a-f]{64})'", body)
    if not obj or not digest:
        raise SetupError("DEPS node/linux entry has no object or sha256")
    return obj.group(1), digest.group(1)


def ensure_clang(engine, dry):
    if engine.clang.is_file():
        return
    if os.environ.get("YOKO_CLANG_DIR"):
        raise SetupError("%s is missing" % engine.clang)
    if dry:
        print("yoko: would fetch Chromium clang")
        return
    print("yoko: fetching Chromium clang", flush=True)
    run([sys.executable, "-B", "tools/clang/scripts/update.py"], cwd=engine.src)
    if not engine.clang.is_file():
        raise SetupError("update.py did not install %s" % engine.clang)


def ensure_rust(engine, dry):
    if engine.rustc.is_file():
        return
    if os.environ.get("YOKO_RUST_DIR"):
        raise SetupError("%s is missing" % engine.rustc)
    if dry:
        print("yoko: would fetch Rust for the Chromium build")
        return
    print("yoko: fetching Rust", flush=True)
    run([sys.executable, "-B", "tools/rust/update_rust.py"], cwd=engine.src)
    if not engine.rustc.is_file():
        raise SetupError("update_rust.py did not install %s" % engine.rustc)


def ensure_gn(engine, dry):
    if engine.gn.is_file():
        return
    if os.environ.get("YOKO_GN"):
        raise SetupError("%s is missing" % engine.gn)
    revision = deps_gn_revision(engine.src)
    url = GN_URL % revision
    if dry:
        print("yoko: would fetch GN %s to %s" % (revision[:12], engine.gn))
        return
    print("yoko: fetching GN %s" % revision[:12], flush=True)
    engine.gn.parent.mkdir(parents=True, exist_ok=True)
    archive = engine.work / "gn.zip.partial"
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "yoko-setup"})
        with urllib.request.urlopen(request, timeout=120) as response:
            archive.write_bytes(response.read())
        with zipfile.ZipFile(archive) as package:
            member = "gn" if "gn" in package.namelist() else package.namelist()[0]
            engine.gn.write_bytes(package.read(member))
        engine.gn.chmod(0o755)
    finally:
        archive.unlink(missing_ok=True)
    if not engine.gn.is_file():
        raise SetupError("GN download did not produce %s" % engine.gn)


def expected_node_version(tree):
    path = tree / "third_party" / "node" / "update_node_binaries"
    match = re.search(r'NODE_VERSION="([^"]+)"', path.read_text(encoding="utf-8"))
    if not match:
        raise SetupError("%s has no NODE_VERSION" % path)
    return match.group(1)


def node_version(path):
    result = run([path, "--version"], capture=True)
    return result.stdout.strip()


def fetch_arm64_node(engine, version, dry):
    node_root = engine.work / "tools" / "node"
    directory = "node-%s-linux-arm64" % version
    target = node_root / directory
    current = node_root / "current"
    if dry:
        print(
            "yoko: would fetch node %s (linux-arm64) to %s"
            % (version, engine.node)
        )
        return
    print("yoko: fetching node %s (linux-arm64)" % version, flush=True)
    node_root.mkdir(parents=True, exist_ok=True)
    filename = directory + ".tar.xz"
    sums_url = "https://nodejs.org/dist/%s/SHASUMS256.txt" % version
    request = urllib.request.Request(
        sums_url, headers={"User-Agent": "yoko-setup"}
    )
    with urllib.request.urlopen(request, timeout=120) as response:
        sums = response.read().decode("utf-8")
    expected = None
    for line in sums.splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1] == filename:
            expected = parts[0]
            break
    if expected is None:
        raise SetupError("%s does not list %s" % (sums_url, filename))
    archive = node_root / (filename + ".partial")
    url = "https://nodejs.org/dist/%s/%s" % (version, filename)
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "yoko-setup"})
        with urllib.request.urlopen(request, timeout=120) as response:
            with archive.open("wb") as output_file:
                shutil.copyfileobj(response, output_file, 1024 * 1024)
        actual = sha256(archive)
        if actual != expected:
            raise SetupError(
                "node archive has sha256 %s, expected %s" % (actual, expected)
            )
        temporary = Path(tempfile.mkdtemp(prefix=".node-", dir=node_root))
        try:
            run(["tar", "-xf", archive, "-C", temporary])
            extracted = temporary / directory
            if not (extracted / "bin" / "node").is_file():
                raise SetupError("node archive has no %s/bin/node" % directory)
            if target.exists():
                shutil.rmtree(target)
            extracted.rename(target)
        finally:
            shutil.rmtree(temporary, ignore_errors=True)
    finally:
        archive.unlink(missing_ok=True)
    link = node_root / (".current.%d" % os.getpid())
    link.symlink_to(directory)
    if current.is_symlink() or current.is_file():
        current.unlink()
    elif current.is_dir():
        shutil.rmtree(current)
    link.rename(current)
    if not engine.node.is_file():
        raise SetupError("node download did not produce %s" % engine.node)


def ensure_node(engine, dry):
    expected = expected_node_version(engine.src)
    if engine.node.is_file():
        actual = node_version(engine.node)
        if actual != expected:
            raise SetupError(
                "node at %s is %s, Chromium needs %s; point YOKO_NODE at that "
                "version or unset it" % (engine.node, actual, expected)
            )
        return
    if os.environ.get("YOKO_NODE"):
        raise SetupError("%s is missing" % engine.node)
    if common.host_arm64():
        fetch_arm64_node(engine, expected, dry)
        return
    obj, digest = deps_node(engine.src)
    if dry:
        print("yoko: would fetch node %s to %s" % (obj[:12], engine.node))
        return
    print("yoko: fetching node %s" % obj[:12], flush=True)
    node_root = engine.src / "third_party" / "node" / "linux"
    node_root.mkdir(parents=True, exist_ok=True)
    archive = node_root / "node.tar.gz.partial"
    url = "https://storage.googleapis.com/chromium-nodejs/%s" % obj
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "yoko-setup"})
        with urllib.request.urlopen(request, timeout=120) as response:
            with archive.open("wb") as output_file:
                shutil.copyfileobj(response, output_file, 1024 * 1024)
        actual_digest = sha256(archive)
        if actual_digest != digest:
            raise SetupError(
                "node archive has sha256 %s, expected %s"
                % (actual_digest, digest)
            )
        temporary = Path(tempfile.mkdtemp(prefix=".node-", dir=node_root))
        try:
            run(["tar", "-xzf", archive, "-C", temporary])
            roots = [entry for entry in temporary.iterdir() if entry.is_dir()]
            if len(roots) != 1:
                raise SetupError("node archive has no single directory")
            target = node_root / "node-linux-x64"
            if target.exists():
                shutil.rmtree(target)
            roots[0].rename(target)
        finally:
            shutil.rmtree(temporary, ignore_errors=True)
    finally:
        archive.unlink(missing_ok=True)
    if not engine.node.is_file():
        raise SetupError("node download did not produce %s" % engine.node)


def find_libclang(engine):
    value = os.environ.get("YOKO_LIBCLANG")
    if value:
        path = Path(value).expanduser()
        if path.is_file():
            return path.resolve()
        raise SetupError("YOKO_LIBCLANG is not a file: %s" % path)
    candidates = []
    for directory in (engine.clang_dir / "lib", Path("/usr/lib"), Path("/usr/lib64")):
        candidates.extend(
            [
                directory / "libclang.so",
                directory / "libclang.so.23",
                directory / "libclang.so.1",
            ]
        )
    for name in ("clang-23", "clang"):
        found = shutil.which(name)
        if found:
            prefix = Path(found).resolve().parent.parent
            candidates.append(prefix / "lib" / "libclang.so")
            candidates.append(prefix / "lib64" / "libclang.so")
    for candidate in candidates:
        if candidate.is_file():
            return candidate.resolve()
    return None


def ensure_bindgen(engine, dry):
    if not (engine.rust_dir / "bin" / "bindgen").is_file():
        return
    target = engine.rust_dir / "lib" / "libclang.so"
    if target.exists() or target.is_symlink():
        return
    source = find_libclang(engine)
    if source is None:
        raise SetupError(
            "bindgen at %s needs libclang; set YOKO_LIBCLANG"
            % (engine.rust_dir / "bin" / "bindgen")
        )
    if dry:
        print("yoko: would link %s to %s" % (source, target))
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    target.symlink_to(source)
    print("yoko: linked %s for bindgen" % source)


def host_node_cpu():
    machine = platform.machine().lower()
    if machine in ("aarch64", "arm64"):
        return "arm64"
    if machine in ("x86_64", "amd64"):
        return "x64"
    return None


def host_libc():
    name = platform.libc_ver()[0].lower()
    return "musl" if "musl" in name else "glibc"


def can_run_gperf(path):
    try:
        result = subprocess.run(
            [str(path), "--version"], text=True, capture_output=True, timeout=20
        )
    except (OSError, subprocess.SubprocessError):
        return False
    return result.returncode == 0 and "gperf" in (result.stdout + result.stderr).lower()


def ensure_gperf(engine, dry):
    target = engine.src / "third_party" / "gperf" / "cipd" / "bin" / "gperf"
    if not target.parent.is_dir() or can_run_gperf(target):
        return
    value = os.environ.get("YOKO_GPERF") or shutil.which("gperf")
    if not value:
        raise SetupError(
            "%s cannot run on this host and no gperf was found; set YOKO_GPERF"
            % target
        )
    source = Path(value).expanduser().resolve()
    if not source.is_file():
        raise SetupError("YOKO_GPERF is not a file: %s" % source)
    if dry:
        print("yoko: would use %s for the CIPD gperf at %s" % (source, target))
        return
    temporary = target.with_name(target.name + ".yoko-new")
    temporary.unlink(missing_ok=True)
    temporary.symlink_to(source)
    target.unlink()
    temporary.rename(target)
    if not can_run_gperf(target):
        raise SetupError("gperf at %s still does not run" % target)
    print("yoko: using host gperf %s" % source)


def ensure_devtools_packages(engine, dry):
    root = engine.src / "third_party" / "devtools-frontend" / "src"
    lock_path = root / "package-lock.json"
    if not lock_path.is_file() or not (root / "node_modules").is_dir():
        return
    cpu = host_node_cpu()
    if cpu is None:
        return
    libc = host_libc()
    try:
        lock = json.loads(lock_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise SetupError("%s is not valid JSON: %s" % (lock_path, error)) from error
    for name, meta in lock.get("packages", {}).items():
        if not name.startswith("node_modules/") or not isinstance(meta, dict):
            continue
        if "linux" not in (meta.get("os") or []):
            continue
        if cpu not in (meta.get("cpu") or []):
            continue
        libcs = meta.get("libc") or []
        if libcs and libc not in libcs:
            continue
        target = root / name
        if target.exists():
            continue
        resolved = meta.get("resolved")
        integrity = meta.get("integrity")
        if not resolved or not integrity:
            continue
        if dry:
            print("yoko: would install %s for %s" % (name, cpu))
            continue
        print("yoko: installing %s for %s" % (name, cpu), flush=True)
        if not integrity.startswith("sha512-"):
            raise SetupError("%s has an unsupported integrity: %s" % (name, integrity))
        expected = base64.b64decode(integrity[len("sha512-"):])
        temporary = Path(tempfile.mkdtemp(prefix=".node-pkg-", dir=root))
        archive = temporary / "package.tgz"
        try:
            request = urllib.request.Request(
                resolved, headers={"User-Agent": "yoko-setup"}
            )
            with urllib.request.urlopen(request, timeout=120) as response:
                with archive.open("wb") as output_file:
                    shutil.copyfileobj(response, output_file, 1024 * 1024)
            actual = hashlib.sha512(archive.read_bytes()).digest()
            if actual != expected:
                raise SetupError("%s has an unexpected sha512" % name)
            with tarfile.open(archive, "r:gz") as package:
                members = package.getmembers()
                if any(not member.name.startswith("package/") for member in members):
                    raise SetupError("%s has an unexpected tar layout" % name)
                package.extractall(temporary, filter="data")
            source = temporary / "package"
            if not source.is_dir():
                raise SetupError("%s has no package directory" % name)
            target.parent.mkdir(parents=True, exist_ok=True)
            source.rename(target)
        finally:
            shutil.rmtree(temporary, ignore_errors=True)
    if not dry:
        print("yoko: devtools packages for %s are present" % cpu, flush=True)


def ensure_sysroots(engine, dry):
    if not sys.platform.startswith("linux"):
        return
    arches = ("arm64", "armhf") if platform.machine() == "aarch64" else ("amd64", "i386")
    linux = engine.src / "build" / "linux"
    script = linux / "sysroot_scripts" / "install-sysroot.py"
    for arch in arches:
        directory = linux / ("debian_bullseye_%s-sysroot" % arch)
        if directory.is_dir():
            continue
        if dry:
            print("yoko: would install %s" % directory)
            continue
        run([sys.executable, str(script), "--arch=%s" % arch], cwd=engine.src)
        if not directory.is_dir():
            raise SetupError("sysroot script did not create %s" % directory)


def ensure_compile_sdk(engine, dry):
    if engine.compile_sdk.is_dir():
        return
    if os.environ.get("YOKO_COMPILE_SDK"):
        raise SetupError("%s is missing" % engine.compile_sdk)
    url = os.environ.get("YOKO_COMPILE_SDK_GIT", COMPILE_SDK_GIT)
    revision = os.environ.get("YOKO_COMPILE_SDK_REV", COMPILE_SDK_REV)
    if dry:
        print(
            "yoko: would fetch %s at %s to %s"
            % (engine.compile_sdk.name, revision[:12], engine.compile_sdk_dir)
        )
        return
    if engine.compile_sdk_dir.exists():
        raise SetupError(
            "%s exists without %s; remove it or set YOKO_COMPILE_SDK"
            % (engine.compile_sdk_dir, engine.compile_sdk.name)
        )
    engine.compile_sdk_dir.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(
        tempfile.mkdtemp(prefix=".sdk-", dir=engine.compile_sdk_dir.parent)
    )
    try:
        run(["git", "init", "-q", str(temporary)])
        run(["git", "-C", str(temporary), "remote", "add", "origin", url])
        run(["git", "-C", str(temporary), "sparse-checkout", "init", "--cone"])
        run(
            [
                "git",
                "-C",
                str(temporary),
                "sparse-checkout",
                "set",
                engine.compile_sdk.name,
            ]
        )
        run(
            [
                "git",
                "-C",
                str(temporary),
                "fetch",
                "--depth",
                "1",
                "origin",
                revision,
            ]
        )
        run(["git", "-C", str(temporary), "checkout", "-q", "FETCH_HEAD"])
        if not (temporary / engine.compile_sdk.name / "SDKSettings.plist").is_file():
            raise SetupError(
                "%s at %s has no %s"
                % (url, revision[:12], engine.compile_sdk.name)
            )
        (temporary / ".yoko-sdk-rev").write_text(revision + "\n", encoding="utf-8")
        temporary.rename(engine.compile_sdk_dir)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)
    if not engine.compile_sdk.is_dir():
        raise SetupError("compile SDK fetch did not produce %s" % engine.compile_sdk)


def link_sdk_state(link_sdk):
    marker = link_sdk / ".yoko-link-sdk.json"
    if not marker.is_file():
        return None
    try:
        return json.loads(marker.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return None


def _link_or_copy(source, destination):
    try:
        os.link(source, destination)
    except OSError:
        shutil.copy2(source, destination)


def ensure_link_sdk(engine, paths, dry):
    link_sdk = paths.link_sdk
    base = paths.link_sdk_base
    if not base.is_dir():
        raise SetupError(
            "%s is missing; set YOKO_LINK_SDK_BASE_%s to an installed theos SDK"
            % (base, paths.name.upper())
        )
    if not dry and not engine.compile_sdk.is_dir():
        raise SetupError("%s is missing" % engine.compile_sdk)
    explicit = bool(os.environ.get("YOKO_LINK_SDK_%s" % paths.name.upper()))
    state = link_sdk_state(link_sdk)
    wanted = {
        "slice": paths.name,
        "base": str(base),
        "compile_sdk": str(engine.compile_sdk),
    }
    if link_sdk.is_dir() and explicit:
        if not (link_sdk / "SDKSettings.plist").is_file():
            raise SetupError("%s has no SDKSettings.plist" % link_sdk)
        return
    if link_sdk.is_dir() and state == wanted:
        refresh_link_sdk_frameworks(engine, link_sdk, dry)
        return
    if link_sdk.exists():
        if explicit:
            raise SetupError("%s is not a usable SDK" % link_sdk)
        if state is None:
            raise SetupError(
                "%s exists without .yoko-link-sdk.json; remove it or set "
                "YOKO_LINK_SDK_%s" % (link_sdk, paths.name.upper())
            )
    if dry:
        print("yoko: would make %s from %s" % (link_sdk, base))
        return
    print("yoko: making %s from %s" % (link_sdk, base), flush=True)
    link_sdk.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".link-sdk-", dir=link_sdk.parent))
    try:
        shutil.rmtree(temporary)
        shutil.copytree(
            base,
            temporary,
            symlinks=True,
            copy_function=_link_or_copy,
        )
        refresh_link_sdk_frameworks(engine, temporary, dry, root=temporary)
        (temporary / ".yoko-link-sdk.json").write_text(
            json.dumps(wanted, indent=2) + "\n", encoding="utf-8"
        )
        if link_sdk.exists():
            shutil.rmtree(link_sdk)
        temporary.rename(link_sdk)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)
    if not link_sdk.is_dir():
        raise SetupError("link SDK was not created at %s" % link_sdk)


def refresh_link_sdk_frameworks(engine, link_sdk, dry, root=None):
    target = link_sdk if root is None else root
    compile_frameworks = engine.compile_sdk / "System" / "Library" / "Frameworks"
    link_frameworks = target / "System" / "Library" / "Frameworks"
    if not compile_frameworks.is_dir() or not link_frameworks.is_dir():
        return
    # only missing framework directories are joined in; libSystem,
    # libc++ and the startup objects stay those of the link SDK's base
    for framework in sorted(compile_frameworks.iterdir()):
        if not framework.name.endswith(".framework"):
            continue
        destination = link_frameworks / framework.name
        if destination.exists() or destination.is_symlink():
            continue
        if dry:
            print("yoko: would link %s into %s" % (framework.name, link_sdk))
            continue
        destination.symlink_to(framework)


def ensure_crt(engine, paths, dry, required):
    if not paths.crt_source.is_file():
        if required:
            raise SetupError(
                "%s is missing; set YOKO_CRT_SOURCE_%s to crt1.3.1.o"
                % (paths.crt_source, paths.name.upper())
            )
        return
    destination = paths.crt_dir / "crt1.3.1.o"
    if destination.is_file() and sha256(destination) == sha256(paths.crt_source):
        return
    if dry:
        print("yoko: would copy %s to %s" % (paths.crt_source, destination))
        return
    paths.crt_dir.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_name(destination.name + ".partial")
    shutil.copy2(paths.crt_source, temporary)
    temporary.replace(destination)
    print("yoko: copied crt1.3.1.o to %s" % destination, flush=True)


def _fat_header(path):
    try:
        with path.open("rb") as stream:
            head = stream.read(4)
    except OSError:
        return None
    if len(head) != 4:
        return None
    if head in (b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca",
                b"\xca\xfe\xba\xbf", b"\xbf\xba\xfe\xca"):
        return head
    return None


def _thin_fat_file(lipo, path, arch, dry):
    if _fat_header(path) is None:
        return False
    info = output([lipo, "-info", path])
    if arch not in info:
        return False
    if dry:
        print("yoko: would thin %s to %s" % (path, arch))
        return True
    temporary = path.with_name(path.name + ".yoko-thin")
    temporary.unlink(missing_ok=True)
    try:
        run([lipo, "-thin", arch, path, "-output", temporary])
        if _fat_header(temporary) is not None:
            raise SetupError("%s is still fat after lipo" % path)
        mode = path.stat().st_mode & 0o777
        temporary.chmod(mode)
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)
    return True


def ensure_thin_slice(engine, paths, dry):
    if os.sysconf("SC_PAGE_SIZE") <= 4096:
        return
    lipo = engine.lipo
    if lipo is None:
        raise SetupError("lipo is missing; cannot thin the 16 KiB link SDK")
    roots = [paths.link_sdk]
    if paths.crt_dir.is_dir():
        roots.append(paths.crt_dir)
    thinned = 0
    for root in roots:
        for path in sorted(root.rglob("*")):
            if path.is_symlink() or not path.is_file():
                continue
            if _thin_fat_file(lipo, path, paths.name, dry):
                thinned += 1
    if thinned:
        print(
            "yoko: thinned %d fat files in %s for 16 KiB pages"
            % (thinned, paths.link_sdk),
            flush=True,
        )


def sdk_version(path):
    with (path / "SDKSettings.plist").open("rb") as stream:
        return plistlib.load(stream).get("Version", "")


def write_setup(engine):
    def version(argv, fallback=""):
        try:
            text = output(argv)
        except SetupError:
            return fallback
        first = text.splitlines()[0] if text else ""
        return first

    data = {
        "chromium": common.CHROMIUM_VERSION,
        "tree": str(engine.src),
        "compile_sdk": {
            "path": str(engine.compile_sdk),
            "version": sdk_version(engine.compile_sdk)
            if (engine.compile_sdk / "SDKSettings.plist").is_file()
            else "",
        },
        "link_sdks": {
            name: {
                "path": str(engine.slice(name).link_sdk),
                "base": str(engine.slice(name).link_sdk_base),
                "version": sdk_version(engine.slice(name).link_sdk)
                if (engine.slice(name).link_sdk / "SDKSettings.plist").is_file()
                else "",
                "crt": str(engine.slice(name).crt_dir / "crt1.3.1.o")
                if (engine.slice(name).crt_dir / "crt1.3.1.o").is_file()
                else "",
            }
            for name in ("armv7", "arm64")
        },
        "clang": version([engine.clang, "--version"]),
        "rust": version([engine.rustc, "--version"]),
        "gn": version([engine.gn, "--version"]),
        "node": version([engine.node, "--version"]),
        "builtins": str(engine.builtins_archive)
        if engine.builtins_archive
        else "",
    }
    path = engine.work / "setup.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    print("yoko: wrote %s" % path, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run", action="store_true", help="print the decisions only"
    )
    args = parser.parse_args()
    engine = common.layout()

    if not engine.src.is_dir():
        raise SetupError(
            "%s is missing; run tools/engine/fetch.py first" % engine.src
        )
    if not (engine.src / ".yoko-source-sha256").is_file():
        raise SetupError("%s has no verified source marker" % engine.src)

    ensure_clang(engine, args.dry_run)
    ensure_rust(engine, args.dry_run)
    ensure_bindgen(engine, args.dry_run)
    ensure_gn(engine, args.dry_run)
    ensure_gperf(engine, args.dry_run)
    ensure_node(engine, args.dry_run)
    ensure_devtools_packages(engine, args.dry_run)
    ensure_sysroots(engine, args.dry_run)
    ensure_compile_sdk(engine, args.dry_run)
    for name in ("armv7", "arm64"):
        paths = engine.slice(name)
        ensure_link_sdk(engine, paths, args.dry_run)
        ensure_crt(engine, paths, args.dry_run, required=(name == "armv7"))
        ensure_thin_slice(engine, paths, args.dry_run)
    if not args.dry_run:
        builtins = Path(__file__).with_name("builtins.py")
        run([sys.executable, "-B", str(builtins)])
        write_setup(engine)


if __name__ == "__main__":
    try:
        main()
    except (SetupError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
