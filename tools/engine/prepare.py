#!/usr/bin/env python3
"""apply the Yoko patch series and copy the engine overlay into Chromium

the series is read from patches/ios/manifest.txt, which pins each patch's
sha256 and its order. the pristine files the patches touch are kept in the
build work area, so a partial or failed apply can be restored and tried again.
applying the same manifest to the same tree is a no-op, and a changed
manifest replays the series from the pristine files.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402


class PrepareError(RuntimeError):
    pass


def file_hash(path):
    if not os.path.lexists(path):
        return None
    if path.is_symlink():
        raise PrepareError("%s is a symlink, not a patchable file" % path)
    if not path.is_file():
        raise PrepareError("%s is not a regular file" % path)
    return common.sha256_file(path)


def clean_relative(text):
    if text.startswith('"') or text.endswith('"'):
        raise PrepareError("quoted patch paths are not supported: %s" % text)
    path = PurePosixPath(text)
    if path.is_absolute() or not path.parts or ".." in path.parts:
        raise PrepareError("patch path is not relative to the source tree: %s" % text)
    return path.as_posix()


def touched_paths(entries):
    paths = set()
    for name, path, _digest in entries:
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError as error:
            raise PrepareError("%s is not a text patch: %s" % (path, error)) from error
        for line in text.splitlines():
            match = re.match(r"^diff --git a/(.*) b/(.*)$", line)
            if match:
                paths.add(clean_relative(match.group(1)))
                paths.add(clean_relative(match.group(2)))
                continue
            match = re.match(r"^--- a/(.+)$", line)
            if match:
                paths.add(clean_relative(match.group(1).split("\t")[0]))
                continue
            match = re.match(r"^\+\+\+ b/(.+)$", line)
            if match:
                paths.add(clean_relative(match.group(1).split("\t")[0]))
                continue
            match = re.match(r"^rename from (.+)$", line)
            if match:
                paths.add(clean_relative(match.group(1)))
                continue
            match = re.match(r"^rename to (.+)$", line)
            if match:
                paths.add(clean_relative(match.group(1)))
                continue
    return sorted(paths)


def state_path(engine):
    return engine.patch_state / "state.json"


def load_state(engine):
    path = state_path(engine)
    if not path.is_file():
        return None
    try:
        state = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise PrepareError("%s is not valid JSON: %s" % (path, error)) from error
    if not isinstance(state, dict) or "touched" not in state:
        raise PrepareError("%s has no touched file list" % path)
    return state


def save_state(engine, state):
    engine.patch_state.mkdir(parents=True, exist_ok=True)
    path = state_path(engine)
    temporary = path.with_name(path.name + ".partial")
    temporary.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def current_hashes(tree, touched):
    return {rel: file_hash(tree / rel) for rel in touched}


def matches(tree, hashes):
    for rel, expected in hashes.items():
        if file_hash(tree / rel) != expected:
            return False
    return True


def restore(engine, state):
    tree = engine.src
    pristine = engine.patch_state / "pristine"
    for rel in state.get("touched", []):
        target = tree / rel
        backup = pristine / rel
        if backup.is_file():
            target.parent.mkdir(parents=True, exist_ok=True)
            temporary = target.with_name(target.name + ".yoko-restore")
            shutil.copy2(backup, temporary)
            temporary.replace(target)
        elif target.exists() or target.is_symlink():
            if target.is_dir() and not target.is_symlink():
                shutil.rmtree(target)
            else:
                target.unlink()
    print("yoko: restored %d pristine files" % len(state.get("touched", [])))



def captured_mtimes(tree, touched):
    mtimes = {}
    for rel in touched:
        target = tree / rel
        if target.is_file():
            stat = target.stat()
            mtimes[rel] = (stat.st_atime_ns, stat.st_mtime_ns)
    return mtimes


def preserve_unchanged_mtimes(tree, final, previous_final, before, mtimes):
    for rel, value in final.items():
        if value is None or value != previous_final.get(rel):
            continue
        if before.get(rel) != value or rel not in mtimes:
            continue
        target = tree / rel
        if target.is_file():
            # ninja compares mtimes; rewriting identical patch content should
            # not rebuild every dependent
            os.utime(target, ns=mtimes[rel])


def snapshot(engine, touched):
    tree = engine.src
    pristine = engine.patch_state / "pristine"
    if pristine.exists():
        shutil.rmtree(pristine)
    pristine.mkdir(parents=True, exist_ok=True)
    hashes = {}
    for rel in touched:
        target = tree / rel
        value = file_hash(target)
        hashes[rel] = value
        if value is None:
            continue
        backup = pristine / rel
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(target, backup)
    return hashes


def apply_patch(engine, path, *flags):
    # git otherwise skips paths relative to the enclosing yoko checkout
    return subprocess.run(
        ["git", "apply", *flags, "--whitespace=nowarn", str(path)],
        cwd=engine.src,
        env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(engine.src.parent.resolve())),
        text=True,
        capture_output=True,
    )


def reverse_check(engine, entries):
    for name, path, _digest in entries:
        result = apply_patch(engine, path, "--reverse", "--check")
        if result.returncode == 0:
            raise PrepareError(
                "%s already applies in reverse to the source tree; the tree is "
                "not pristine and has no recorded patch state" % name
            )


def apply_series(engine, entries):
    for name, path, _digest in entries:
        print("yoko: applying %s" % name, flush=True)
        result = apply_patch(engine, path)
        if result.returncode != 0:
            detail = (result.stderr or result.stdout or "").strip()
            raise PrepareError("git apply %s failed: %s" % (name, detail))


def overlay_digest(source):
    digest = hashlib.sha256()
    for path in sorted(source.rglob("*")):
        if path.is_dir():
            continue
        rel = path.relative_to(source).as_posix()
        digest.update(rel.encode("utf-8") + b"\0")
        digest.update(common.sha256_file(path).encode("ascii") + b"\n")
    return digest.hexdigest()


def import_overlay(engine):
    source = engine.root / "engine" / "yoko_ios"
    if not (source / "BUILD.gn").is_file():
        raise PrepareError("%s has no BUILD.gn" % source)
    target = engine.src / "yoko_ios"
    if target.is_symlink():
        raise PrepareError("%s must be a directory" % target)
    target.mkdir(exist_ok=True)
    files = set()
    for path in sorted(source.rglob("*")):
        if "__pycache__" in path.parts or path.suffix == ".pyc":
            continue
        if path.is_symlink():
            raise PrepareError("unexpected link in overlay: %s" % path)
        dest = target / path.relative_to(source)
        if dest.is_symlink():
            raise PrepareError("unexpected link in imported overlay: %s" % dest)
        if path.is_dir():
            dest.mkdir(exist_ok=True)
            continue
        files.add(dest)
        if file_hash(dest) == file_hash(path):
            continue
        # ninja compares mtimes, even when a checkout restored an older file
        with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
            fresh = Path(tmp) / path.name
            shutil.copy(path, fresh)
            fresh.replace(dest)
    for dest in sorted(target.rglob("*"), reverse=True):
        if dest.is_symlink():
            raise PrepareError("unexpected link in imported overlay: %s" % dest)
        if dest.is_dir():
            if not any(dest.iterdir()):
                dest.rmdir()
        elif dest not in files:
            dest.unlink()
    print("yoko: overlay is at %s" % target)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run", action="store_true", help="print the decisions only"
    )
    parser.add_argument(
        "--reset",
        action="store_true",
        help="restore the recorded pristine files and drop the patch state",
    )
    parser.add_argument(
        "--status", action="store_true", help="print the recorded patch state"
    )
    args = parser.parse_args()
    engine = common.layout()

    if not engine.src.is_dir() or not (engine.src / "BUILD.gn").is_file():
        raise PrepareError("%s is not a Chromium tree" % engine.src)

    state = load_state(engine)
    if args.status:
        if state is None:
            print("yoko: no patch state")
        else:
            print(
                "yoko: state %s for manifest %s"
                % (state.get("status", "?"), state.get("manifest", "?"))
            )
            print("yoko: %d touched files" % len(state.get("touched", [])))
        return

    if args.reset:
        if state is None:
            print("yoko: no patch state to restore")
            return
        if args.dry_run:
            print("yoko: would restore %d files from pristine" % len(state["touched"]))
            return
        restore(engine, state)
        (engine.patch_state / "state.json").unlink(missing_ok=True)
        shutil.rmtree(engine.patch_state / "pristine", ignore_errors=True)
        (engine.src / ".yoko-prepared").unlink(missing_ok=True)
        print("yoko: patch state cleared")
        return

    entries = common.read_patch_manifest(engine.manifest, engine.patches)
    manifest_digest = common.sha256_file(engine.manifest)
    touched = touched_paths(entries)

    if state is not None:
        if state.get("manifest") == manifest_digest:
            if state.get("status") == "applied" and matches(
                engine.src, state.get("final", {})
            ):
                print("yoko: patch series is already applied")
                if args.dry_run:
                    print("yoko: would import %s" % (engine.root / "engine" / "yoko_ios"))
                    return
                import_overlay(engine)
                write_ready(engine, manifest_digest)
                return
            if args.dry_run:
                print("yoko: would restore the pristine files and reapply the series")
                return
            previous_final = state.get("final") or {}
            before = current_hashes(engine.src, touched)
            mtimes = captured_mtimes(engine.src, touched)
            restore(engine, state)
            apply_entries(
                engine,
                entries,
                manifest_digest,
                touched,
                state,
                previous_final=previous_final,
                before=before,
                mtimes=mtimes,
            )
        else:
            if args.dry_run:
                print("yoko: manifest changed; would restore the old pristine files")
                return
            previous_final = state.get("final") or {}
            before = current_hashes(engine.src, touched)
            mtimes = captured_mtimes(engine.src, touched)
            restore(engine, state)
            (engine.patch_state / "pristine").exists() and shutil.rmtree(
                engine.patch_state / "pristine"
            )
            apply_entries(
                engine,
                entries,
                manifest_digest,
                touched,
                None,
                previous_final=previous_final,
                before=before,
                mtimes=mtimes,
            )
    else:
        if args.dry_run:
            print("yoko: would record pristine copies of %d files" % len(touched))
            for name, _path, _digest in entries:
                print("yoko: would apply %s" % name)
            print("yoko: would import %s" % (engine.root / "engine" / "yoko_ios"))
            return
        if entries and not state:
            reverse_check(engine, entries)
        apply_entries(engine, entries, manifest_digest, touched, None)

    if not args.dry_run:
        import_overlay(engine)
        write_ready(engine, manifest_digest)


def apply_entries(
    engine,
    entries,
    manifest_digest,
    touched,
    old_state,
    previous_final=None,
    before=None,
    mtimes=None,
):
    if old_state is not None:
        # the files are pristine again; take the baseline from the tree now
        pass
    pristine_hashes = snapshot(engine, touched)
    state = {
        "manifest": manifest_digest,
        "patches": [name for name, _path, _digest in entries],
        "touched": touched,
        "pristine": pristine_hashes,
        "final": None,
        "status": "applying",
    }
    save_state(engine, state)
    try:
        apply_series(engine, entries)
    except PrepareError as error:
        restore(engine, state)
        state["status"] = "failed"
        state["error"] = str(error)
        save_state(engine, state)
        raise
    state["final"] = current_hashes(engine.src, touched)
    preserve_unchanged_mtimes(
        engine.src,
        state["final"],
        previous_final or {},
        before or {},
        mtimes or {},
    )
    state["status"] = "applied"
    state.pop("error", None)
    save_state(engine, state)
    linker = engine.src / "build" / "toolchain" / "apple" / "linker_driver.py"
    if linker.is_file():
        linker.chmod(0o755)


def write_ready(engine, manifest_digest):
    overlay = overlay_digest(engine.src / "yoko_ios")
    (engine.src / ".yoko-prepared").write_text(
        json.dumps(
            {"manifest": manifest_digest, "overlay": overlay}, indent=2
        )
        + "\n",
        encoding="utf-8",
    )
    print("yoko: patch series and overlay are ready")


if __name__ == "__main__":
    try:
        main()
    except (PrepareError, ValueError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
