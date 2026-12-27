#!/usr/bin/env python3
"""fetch the pinned Chromium release into a disposable work tree

the tarball is checked against the published sha256 before it is unpacked.
an unpacked tree is accepted only when its marker carries the same digest.
the extraction happens beside the tree and is renamed into place only after
it succeeds, so a failed run leaves no half tree behind.
"""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402


class FetchError(RuntimeError):
    pass


def sha256_of(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while True:
            chunk = stream.read(1024 * 1024)
            if not chunk:
                return digest.hexdigest()
            digest.update(chunk)


def expected_sha():
    value = os.environ.get("YOKO_ENGINE_SHA256")
    if value and value != common.CHROMIUM_SHA256:
        raise FetchError(
            "YOKO_ENGINE_SHA256 is fixed for Chromium %s: %s"
            % (common.CHROMIUM_VERSION, common.CHROMIUM_SHA256)
        )
    return common.CHROMIUM_SHA256


def check_archive(path):
    if not path.is_file():
        raise FetchError("%s is missing" % path)
    actual = sha256_of(path)
    expected = expected_sha()
    if actual != expected:
        raise FetchError(
            "%s has sha256 %s, expected %s" % (path, actual, expected)
        )


def download(url, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    partial = destination.with_name(destination.name + ".partial")
    print("yoko: downloading %s" % url, flush=True)
    try:
        if shutil.which("curl"):
            subprocess.run(
                [
                    "curl",
                    "--fail",
                    "--location",
                    "--retry",
                    "5",
                    "--retry-delay",
                    "5",
                    "--continue-at",
                    "-",
                    "--output",
                    str(partial),
                    url,
                ],
                check=True,
            )
        else:
            request = urllib.request.Request(
                url, headers={"User-Agent": "yoko-engine-fetch"}
            )
            with urllib.request.urlopen(request, timeout=120) as response:
                with partial.open("wb") as output:
                    shutil.copyfileobj(response, output, 1024 * 1024)
        check_archive(partial)
    except Exception:
        # a partial file is not a download, and must not look like one
        try:
            partial.unlink()
        except OSError:
            pass
        raise
    partial.replace(destination)
    print("yoko: verified %s" % destination, flush=True)


def find_archive(paths):
    for path in paths:
        if path is not None and path.is_file():
            check_archive(path)
            return path
    return None


def validate_tree(tree, expected):
    marker = tree / ".yoko-source-sha256"
    if not marker.is_file():
        return False
    if marker.read_text(encoding="utf-8").strip() != expected:
        return False
    if not (tree / "chrome" / "VERSION").is_file():
        return False
    if not (tree / "BUILD.gn").is_file():
        return False
    return True


def extract(archive, tree, work, expected):
    work.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".extract-", dir=work))
    try:
        print("yoko: extracting %s" % archive, flush=True)
        subprocess.run(
            ["tar", "-xf", str(archive), "-C", str(temporary)],
            check=True,
        )
        roots = [entry for entry in temporary.iterdir() if entry.is_dir()]
        if len(roots) != 1:
            raise FetchError(
                "%s must unpack to one directory, found %d"
                % (archive, len(roots))
            )
        root = roots[0]
        if not root.name.startswith("chromium-"):
            raise FetchError(
                "%s holds %s, not a Chromium source directory"
                % (archive, root.name)
            )
        (root / ".yoko-source-sha256").write_text(
            expected + "\n", encoding="utf-8"
        )
        if not validate_tree(root, expected):
            raise FetchError("%s has no usable Chromium tree" % archive)
        tree.parent.mkdir(parents=True, exist_ok=True)
        # rename can replace the empty output directory meow creates, never a populated tree
        if tree.is_symlink():
            raise FetchError("%s is a symlink" % tree)
        root.rename(tree)
        print("yoko: unpacked %s" % tree, flush=True)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run", action="store_true", help="print the decisions only"
    )
    args = parser.parse_args()

    engine = common.layout()
    expected = expected_sha()
    archive = engine.tarball
    if archive is None:
        archive = engine.dl / common.CHROMIUM_TARBALL

    if validate_tree(engine.src, expected):
        if args.dry_run:
            print("yoko: source is already verified at %s" % engine.src)
            return
        (engine.src / ".yoko-fetch-ok").write_text("verified\n", encoding="utf-8")
        print("yoko: source is already verified at %s" % engine.src)
        return

    if engine.src.is_symlink() or (engine.src.exists() and (not engine.src.is_dir() or any(engine.src.iterdir()))):
        raise FetchError(
            "%s exists without a matching .yoko-source-sha256; "
            "remove it or point YOKO_ENGINE_SRC at another tree"
            % engine.src
        )

    if archive.is_file():
        check_archive(archive)
    else:
        if engine.tarball is not None:
            raise FetchError("%s is missing" % engine.tarball)
        if args.dry_run:
            print("yoko: would download %s" % common.CHROMIUM_URL)
            print("yoko: would extract it to %s" % engine.src)
            return
        url = os.environ.get("YOKO_ENGINE_URL", common.CHROMIUM_URL)
        download(url, archive)

    if args.dry_run:
        print("yoko: would extract %s to %s" % (archive, engine.src))
        return

    extract(archive, engine.src, engine.work, expected)
    (engine.src / ".yoko-fetch-ok").write_text("verified\n", encoding="utf-8")


if __name__ == "__main__":
    try:
        main()
    except (FetchError, OSError, tarfile.TarError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
