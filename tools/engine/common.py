"""paths and small helpers shared by the host-side engine scripts"""

import os
import platform
from dataclasses import dataclass
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[2]

# the source release the arguments and the patch manifest are written for
CHROMIUM_VERSION = "150.0.7871.222"
CHROMIUM_TARBALL = "chromium-%s-lite.tar.xz" % CHROMIUM_VERSION
CHROMIUM_SHA256 = "aa9f3f042c6ab77b0586c829d30af6e08cc485193c134772414187d8a42fc1d0"
CHROMIUM_URL = (
    "https://commondatastorage.googleapis.com/chromium-browser-official/%s"
    % CHROMIUM_TARBALL
)


def _value(name, default=None):
    value = os.environ.get(name)
    if value:
        return value
    return default


def _path(name, default):
    value = _value(name)
    if value is None:
        return Path(default)
    return Path(value).expanduser()


def _find_theos(root):
    for name in ("YOKO_THEOS", "THEOS"):
        value = _value(name)
        if value:
            candidate = Path(value).expanduser()
            return candidate.resolve()
    for parent in (root, *root.parents):
        for candidate in (parent / "tools" / "theos", parent / "theos"):
            if (candidate / "sdks").is_dir():
                return candidate
    return None


def _which(name):
    found = shutil.which(name)
    return Path(found) if found else None


def host_arm64():
    return platform.machine().lower() in ("aarch64", "arm64")


def _tool(theos, name, env_name):
    value = _value(env_name)
    if value:
        return Path(value).expanduser()
    if theos is not None:
        candidate = theos / "toolchain" / "linux" / "iphone" / "bin" / name
        if candidate.is_file():
            return candidate
    found = _which(name)
    return found


def _jobs():
    value = _value("YOKO_JOBS") or _value("MEOW_JOBS")
    if value:
        try:
            jobs = int(value)
        except ValueError as error:
            raise ValueError("YOKO_JOBS must be a number, not %r" % value) from error
        if jobs < 1:
            raise ValueError("YOKO_JOBS must be at least 1")
        return jobs
    return os.cpu_count() or 4


@dataclass(frozen=True)
class SlicePaths:
    name: str
    link_sdk: Path
    link_sdk_base: Path
    crt_dir: Path
    crt_source: Path


@dataclass(frozen=True)
class Layout:
    root: Path
    work: Path
    src: Path
    dl: Path
    artifacts: Path
    theos: object
    compile_sdk: Path
    compile_sdk_dir: Path
    clang_dir: Path
    rust_dir: Path
    gn: Path
    node: Path
    ldid: object
    lipo: object
    jobs: int
    compiler_rt: Path
    builtins_archive: object
    patch_state: Path
    manifest: Path
    patches: Path
    tarball: object

    @property
    def clang(self):
        return self.clang_dir / "bin" / "clang"

    @property
    def llvm_ar(self):
        return self.clang_dir / "bin" / "llvm-ar"

    @property
    def rustc(self):
        return self.rust_dir / "bin" / "rustc"

    def slice(self, name):
        if name not in ("armv7", "arm64"):
            raise ValueError("slice must be armv7 or arm64, not %r" % name)
        upper = name.upper()
        version = _value("YOKO_LINK_SDK_VERSION_%s" % upper, "5.1" if name == "armv7" else "16.5")
        base_default = (
            self.theos / "sdks" / ("iPhoneOS%s.sdk" % version)
            if self.theos is not None
            else self.work / "sdks" / ("iPhoneOS%s.sdk" % version)
        )
        base = _path("YOKO_LINK_SDK_BASE_%s" % upper, base_default)
        return SlicePaths(
            name=name,
            link_sdk=_path(
                "YOKO_LINK_SDK_%s" % upper,
                self.work / "sdks" / ("link-%s.sdk" % name),
            ),
            link_sdk_base=base,
            crt_dir=_path(
                "YOKO_CRT_DIR_%s" % upper,
                self.work / "crt" / name,
            ),
            crt_source=_path(
                "YOKO_CRT_SOURCE_%s" % upper,
                base / "usr" / "lib" / "crt1.3.1.o",
            ),
        )


def layout():
    root = ROOT
    work = _path("YOKO_ENGINE_WORK", root / "build" / "engine")
    src = _path("YOKO_ENGINE_SRC", work / "chromium")
    dl = _path("YOKO_ENGINE_DL", work / "dl")
    artifacts = _path("YOKO_ENGINE_ARTIFACTS", work / "artifacts")
    theos = _find_theos(root)

    compile_version = _value("YOKO_COMPILE_SDK_VERSION", "26.2")
    compile_dir = _path(
        "YOKO_COMPILE_SDK_DIR", work / "sdks" / "iOS-SDKs"
    )
    compile_sdk = _path(
        "YOKO_COMPILE_SDK", compile_dir / ("iPhoneOS%s.sdk" % compile_version)
    )
    clang_dir = _path(
        "YOKO_CLANG_DIR", src / "third_party" / "llvm-build" / "Release+Asserts"
    )
    rust_dir = _path("YOKO_RUST_DIR", src / "third_party" / "rust-toolchain")
    gn_default = src / "buildtools" / "linux64" / "gn"
    if host_arm64():
        installed_gn = _which("gn")
        if installed_gn is not None:
            gn_default = installed_gn
    gn = _path("YOKO_GN", gn_default)
    node_default = (
        work / "tools" / "node" / "current" / "bin" / "node"
        if host_arm64()
        else src / "third_party" / "node" / "linux" / "node-linux-x64" / "bin" / "node"
    )
    node = _path("YOKO_NODE", node_default)

    return Layout(
        root=root,
        work=work,
        src=src,
        dl=dl,
        artifacts=artifacts,
        theos=theos,
        compile_sdk=compile_sdk,
        compile_sdk_dir=compile_dir,
        clang_dir=clang_dir,
        rust_dir=rust_dir,
        gn=gn,
        node=node,
        ldid=_tool(theos, "ldid", "YOKO_LDID"),
        lipo=_tool(theos, "lipo", "YOKO_LIPO"),
        jobs=_jobs(),
        compiler_rt=_path(
            "YOKO_COMPILER_RT_DIR",
            work / "compiler-rt" / "compiler-rt" / "lib" / "builtins",
        ),
        builtins_archive=(
            Path(_value("YOKO_BUILTINS_ARCHIVE")).expanduser()
            if _value("YOKO_BUILTINS_ARCHIVE")
            else None
        ),
        patch_state=_path("YOKO_PATCH_STATE_DIR", work / "patch-state"),
        manifest=_path(
            "YOKO_PATCH_MANIFEST", root / "patches" / "ios" / "manifest.txt"
        ),
        patches=_path("YOKO_PATCH_DIR", root / "patches" / "ios"),
        tarball=(
            Path(_value("YOKO_ENGINE_TARBALL")).expanduser()
            if _value("YOKO_ENGINE_TARBALL")
            else None
        ),
    )


def sha256_file(path):
    import hashlib

    digest = hashlib.sha256()
    with open(path, "rb") as stream:
        while True:
            chunk = stream.read(1024 * 1024)
            if not chunk:
                return digest.hexdigest()
            digest.update(chunk)


def read_patch_manifest(manifest, patches):
    """return (name, path, sha256) entries in manifest order

    the manifest is a sha256 and a patch basename per line; blank lines and
    lines starting with # are comments. every .patch in the directory must be
    listed and none may be listed twice.
    """
    import re

    manifest = Path(manifest)
    patches = Path(patches)
    if not manifest.is_file():
        raise ValueError("%s is missing" % manifest)
    entries = []
    seen = set()
    for number, raw in enumerate(
        manifest.read_text(encoding="utf-8").splitlines(), 1
    ):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) != 2:
            raise ValueError(
                "%s:%d: expected <sha256> <patch>" % (manifest, number)
            )
        expected, name = parts
        if not re.fullmatch(r"[0-9a-f]{64}", expected):
            raise ValueError(
                "%s:%d: sha256 is not 64 lowercase hex digits" % (manifest, number)
            )
        if "/" in name or "\\" in name or not name.endswith(".patch"):
            raise ValueError(
                "%s:%d: %s is not a patch basename" % (manifest, number, name)
            )
        if name in seen:
            raise ValueError("%s:%d: %s is listed twice" % (manifest, number, name))
        seen.add(name)
        path = patches / name
        if not path.is_file():
            raise ValueError("%s: patch is missing" % path)
        actual = sha256_file(path)
        if actual != expected:
            raise ValueError(
                "%s: sha256 is %s, manifest says %s" % (path, actual, expected)
            )
        entries.append((name, path, expected))
    if patches.is_dir():
        extra = sorted(
            path.name
            for path in patches.glob("*.patch")
            if path.name not in seen
        )
        if extra:
            raise ValueError(
                "%s has patches not in the manifest: %s"
                % (patches, ", ".join(extra))
            )
    return entries
