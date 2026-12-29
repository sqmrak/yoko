#!/usr/bin/env python3
"""exercise the overlay and both incremental ninja targets on the host"""

import importlib.util
import io
import json
import os
import plistlib
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "engine"))
import build
import installer
import prepare
import order
import fetch
import pgo


class Installer(unittest.TestCase):
    def test_sandbox_jit(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "Info.plist"
            path.write_bytes(plistlib.dumps({"CFBundleIdentifier": "com.sqmrak.yoko"}))
            filza = installer.configure_sandbox("filza", path)
            self.assertTrue(plistlib.loads(path.read_bytes())["YKInterpreterBuild"])
            self.assertNotIn("dynamic-codesigning", filza)
            trollstore = installer.configure_sandbox("trollstore", path)
            self.assertNotIn("YKInterpreterBuild", plistlib.loads(path.read_bytes()))
            self.assertTrue(trollstore.pop("dynamic-codesigning"))
            self.assertTrue(trollstore.pop("com.apple.developer.kernel.extended-virtual-addressing"))
            self.assertEqual(trollstore, filza)
            self.assertEqual(filza["keychain-access-groups"], ["com.sqmrak.yoko"])
            with self.assertRaises(ValueError):
                installer.configure_sandbox("unknown", path)


class CompilerRuntime(unittest.TestCase):
    def test_repair_sources_without_headers(self):
        spec = importlib.util.spec_from_file_location("compiler_rt", Path(build.__file__).with_name("builtins.py"))
        runtime = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runtime)
        with tempfile.TemporaryDirectory() as root:
            source = Path(root) / "builtins"
            source.mkdir()
            (source / ".yoko-rev").write_text("current")
            (source / "emutls.c").write_text("existing")
            listing = [{"name": name, "type": "file"}
                       for name in ("emutls.c", "int_lib.h", "int_div_impl.inc")]
            def fetch(request, timeout):
                name = request.full_url.rsplit("/", 1)[-1]
                if name.startswith("builtins?"):
                    return io.BytesIO(json.dumps(listing).encode())
                self.assertIn(name, ("int_lib.h", "int_div_impl.inc"))
                return io.BytesIO(name.encode())

            with patch.object(runtime.urllib.request, "urlopen", fetch):
                runtime.fetch_sources(source, "current", 1)
            self.assertEqual((source / "emutls.c").read_text(), "existing")
            for name in ("int_lib.h", "int_div_impl.inc"):
                self.assertEqual((source / name).read_text(), name)


class ProfileArguments(unittest.TestCase):
    def test_empty_fetch_directory(self):
        with tempfile.TemporaryDirectory() as directory:
            src = Path(directory)
            engine = SimpleNamespace(src=src, tarball=None, dl=src)
            with patch.object(fetch.common, "layout", return_value=engine), patch.object(sys, "argv", ["fetch", "--dry-run"]):
                fetch.main()
                (src / "existing").touch()
                with self.assertRaises(fetch.FetchError):
                    fetch.main()

    def test_profile_inputs(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "symbols"
            path.write_text("T __Z3foov\nT _other\n")
            self.assertEqual(order.read_symbols(path, None, {"__Z3foov"}), {"__Z3foov"})
            with self.assertRaises(order.OrderError):
                order.read_symbols(path, None, {"missing"})
            with self.assertRaises(pgo.PgoError):
                pgo.verify(path, "arm64")

    def test_armv7_target(self):
        target = {"arch": "arm", "os": "ios", "target-pointer-width": 32,
                  "data-layout": "darwin", "cpu": "swift", "features": "+vfp4",
                  "has-thread-local": True}
        with patch.object(subprocess, "check_output", return_value=json.dumps(target)) as read:
            spec = json.loads(build.armv7_target("rustc"))
            self.assertIn("armv7s-apple-ios", read.call_args.args[0])
        self.assertEqual(spec["data-layout"], "darwin")
        self.assertEqual(spec["llvm-target"], "armv7-apple-ios")
        self.assertEqual(spec["cpu"], "cortex-a8")
        self.assertNotIn("vfp4", spec["features"])
        self.assertFalse(spec["has-thread-local"])
        for result in ("invalid", "[]", json.dumps(dict(target, arch="aarch64"))):
            with patch.object(subprocess, "check_output", return_value=result):
                with self.assertRaises(build.BuildError):
                    build.armv7_target("rustc")

    def test_slice_profiles(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paths = SimpleNamespace(link_sdk=root, crt_dir=root)
            engine = SimpleNamespace(root=Path(__file__).resolve().parents[1], theos=root,
                                     compile_sdk=root, slice=lambda name: paths)
            profiles = {"YOKO_PGO": "use", "YOKO_ORDER": "use"}
            for arch in ("armv7", "arm64"):
                path = root / (arch + ".profdata")
                path.write_bytes(b"fixture")
                order_path = root / (arch + ".order")
                order_path.write_text("_foo")
                profiles["YOKO_ORDER_FILE_" + arch.upper()] = str(order_path)
                profiles["YOKO_PGO_PROFILE_" + arch.upper()] = str(path)
            with patch.object(build, "sdk_version", return_value="16.5"), patch.dict(os.environ, profiles, clear=True):
                for arch in ("armv7", "arm64"):
                    args = build.render_args(engine, arch)
                    if arch == "armv7":
                        self.assertIn('yoko_startup_object = "' + str(root / "crt1.3.1.o") + '"', args)
                    else:
                        self.assertNotIn("yoko_startup_object", args)
                    self.assertIn('yoko_order_file = "' + str(root / (arch + ".order")) + '"', args)
                    self.assertIn('pgo_data_path = "' + str(root / (arch + ".profdata")) + '"', args)
                    self.assertEqual(args.count("chrome_pgo_phase ="), 1)
                    self.assertIn("chrome_pgo_phase = 2", args)
                    self.assertIn("use_thin_lto = " + ("true" if arch == "arm64" else "false"), args)
                (root / "arm64.profdata").unlink()
                with self.assertRaises(build.BuildError):
                    build.render_args(engine, "arm64")
                os.environ["YOKO_PGO"] = "off"
                args = build.render_args(engine, "arm64")
                self.assertIn("chrome_pgo_phase = 0", args)
                self.assertIn("use_thin_lto = false", args)
                self.assertNotIn("pgo_data_path =", args)


class Incremental(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.engine = SimpleNamespace(root=root, src=root / "src", work=root, jobs=1,
                                      artifacts=root / "artifacts")
        self.engine.src.mkdir()
        self.overlay = root / "engine/yoko_ios"
        self.overlay.mkdir(parents=True)
        (self.overlay / "BUILD.gn").write_text("# test\n")
        (self.overlay / "engine.c").write_text("int value(void) { return 7; }\n")
        self.ui = self.overlay / "ui.c"
        self.ui.write_text("int value(void); int main(void) { return value(); }\n")
        prepare.import_overlay(self.engine)
        self.out = self.engine.src / "out/yoko-arm64"
        self.out.mkdir(parents=True)
        (self.out / "args.gn").write_text("test\n")
        (self.out / "build.ninja").write_text("""rule cc
  command = cc -c $in -o $out
rule link
  command = cc $in -o $out
build engine.o: cc ../../yoko_ios/engine.c
build ui.o: cc ../../yoko_ios/ui.c
build Yoko: link engine.o ui.o
build yoko_ios$:engine: phony engine.o
build yoko_ios$:yoko: phony Yoko
rule dylib
  command = cc -shared $in -o $out
build libyoko.dylib: dylib engine.o
build yoko_ios$:yoko_web: phony libyoko.dylib
""")
        for name in ("content_shell.pak", "icudtl.dat"):
            (self.out / name).write_bytes(b"fixture")

    def compile(self, engines, web=False):
        options = SimpleNamespace(engines=engines, web=web, dry_run=False, gen_only=False, check=False)
        with patch.object(build, "check_required"), patch.object(build, "render_args", return_value="test\n"):
            build.build_slice(self.engine, "arm64", options)

    def test_web_bundle(self):
        (self.overlay / "YKWebView.h").write_text("@class YKWebView;")
        self.compile(False, web=True)
        directory = self.engine.root / "build/lib/web/arm64"
        self.assertEqual(sorted(p.name for p in directory.iterdir()),
                         ["YKWebView.h", "content_shell.pak", "icudtl.dat", "libyoko.dylib"])
        self.assertFalse(self.engine.artifacts.exists())
        (self.out / "icudtl.dat").unlink()
        with self.assertRaises(build.BuildError):
            self.compile(False, web=True)

    def test_ui_edit_and_resume(self):
        self.compile(True)
        self.assertFalse((self.out / "ui.o").exists())
        self.assertFalse(self.engine.artifacts.exists())
        original = (self.out / "engine.o").stat().st_mtime_ns
        self.compile(False)
        app = self.engine.artifacts / "arm64/Yoko"
        self.assertEqual(subprocess.run([app]).returncode, 7)
        binary_time = (self.out / "Yoko").stat().st_mtime_ns
        prepare.import_overlay(self.engine)
        self.compile(False)
        self.assertEqual((self.out / "Yoko").stat().st_mtime_ns, binary_time)
        self.ui.write_text("int value(void); int main(void) { return value() + 1; }\n")
        os.utime(self.ui, (1, 1))
        prepare.import_overlay(self.engine)
        self.compile(False)
        self.assertEqual(subprocess.run([app]).returncode, 8)
        self.assertEqual((self.out / "engine.o").stat().st_mtime_ns, original)
        (self.out / "engine.o").unlink()
        self.compile(True)
        self.assertTrue((self.out / "engine.o").is_file())

    def test_resume_failed_generation(self):
        self.engine.gn = shutil.which("false")
        (self.out / "args.gn").write_text("old\n")
        for _ in range(2):
            with self.assertRaises(build.BuildError):
                self.compile(True)
            self.assertFalse((self.out / "engine.o").exists())
        self.engine.gn = shutil.which("true")
        self.compile(True)
        self.assertFalse((self.out / ".yoko-gn-pending").exists())
        self.assertTrue((self.out / "engine.o").is_file())

    def test_failed_build(self):
        (self.overlay / "engine.c").unlink()
        prepare.import_overlay(self.engine)
        with self.assertRaises(build.BuildError):
            self.compile(True)
        self.assertIn("engine.c", (self.engine.work / "engine-arm64.log").read_text())
        self.assertFalse(self.engine.artifacts.exists())
        (self.overlay / "engine.c").write_text("int value(void) { return 7; }\n")
        prepare.import_overlay(self.engine)
        self.compile(True)
        previous = self.engine.work / "engine-arm64.previous.log"
        self.assertIn("engine.c", previous.read_text())
        self.assertTrue((self.out / "engine.o").is_file())


if __name__ == "__main__":
    unittest.main()
