#!/usr/bin/env python3
"""derive a linker order file from a PGO profile and the symbols of one build

the profile gives a hotness score for every function. the symbol file names
the functions actually present in the executable. the order file puts the hot
ones first, which keeps a page of code together on a 32-bit device. the
explicit YOKO_ORDER=use path in build.py consumes the result.
"""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common  # noqa: E402


class OrderError(RuntimeError):
    pass


def llvm_tool(engine, name):
    value = os.environ.get("YOKO_" + name.upper().replace("-", "_"))
    if value:
        path = Path(value).expanduser()
        if not path.is_file():
            raise OrderError("%s is not a file: %s" % (value, path))
        return path
    candidate = engine.clang_dir / "bin" / name
    if candidate.is_file():
        return candidate
    found = shutil.which(name)
    if found:
        return Path(found)
    raise OrderError("%s is missing" % name)


def read_symbols(path, tool, candidates):
    symbols = set()
    if path.is_file() and path.suffix != ".o":
        for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
            parts = line.split()
            if parts and parts[-1] in candidates:
                symbols.add(parts[-1])
        if not symbols:
            raise OrderError("no profiled symbols in %s" % path)
        return symbols
    paths = sorted(path.rglob("*.o")) if path.is_dir() else [path]
    if not paths:
        raise OrderError("no object files in %s" % path)
    for start in range(0, len(paths), 64):
        result = subprocess.run(
            [str(tool), "--defined-only", "--format=just-symbols", *paths[start:start + 64]],
            check=False, capture_output=True, text=True,
        )
        if result.returncode != 0:
            raise OrderError("llvm-nm failed: %s" % result.stderr.strip())
        for name in result.stdout.splitlines():
            name = name.strip()
            if name in candidates:
                symbols.add(name)
    if not symbols:
        raise OrderError("no profiled symbols in %s" % path)
    return symbols


def profile_scores(profile, tool, top):
    if top > 0:
        result = subprocess.run(
            [str(tool), "show", "--topn=%d" % top, "--counts", str(profile)],
            check=False, capture_output=True, text=True,
        )
        if result.returncode != 0:
            raise OrderError("llvm-profdata could not read %s: %s" % (profile, result.stderr.strip()))
        scores = {}
        for line in result.stdout.splitlines():
            item = re.match(r"^  (.*), max count = (\d+)$", line)
            if item:
                scores[item.group(1)] = int(item.group(2))
        if not scores:
            raise OrderError("%s has no top functions" % profile)
        return scores
    result = subprocess.run(
        [str(tool), "show", "--all-functions", "--counts", str(profile)],
        check=False, capture_output=True, text=True,
    )
    if result.returncode != 0:
        raise OrderError("llvm-profdata could not read %s: %s" % (profile, result.stderr.strip()))
    scores = {}
    current = None
    for line in result.stdout.splitlines():
        label = re.match(r"^  (.*):$", line)
        if label:
            current = label.group(1)
            scores.setdefault(current, 0)
            continue
        values = re.match(r"^\s+Block counts: \[(.*)\]$", line)
        if values and current is not None:
            numbers = [int(part) for part in values.group(1).split(",") if part.strip()]
            scores[current] += sum(numbers)
    if not scores:
        raise OrderError("%s has no function records" % profile)
    return scores


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", required=True)
    parser.add_argument("--symbols", required=True,
                        help="an object directory, an object file, or a symbol file from llvm-nm")
    parser.add_argument("--out", required=True)
    parser.add_argument("--top", type=int, default=20000,
                        help="hot functions from llvm-profdata; 0 reads every function")
    args = parser.parse_args()
    if args.top < 0:
        raise OrderError("--top must be zero or positive")

    engine = common.layout()
    profile = Path(args.profile).expanduser()
    if not profile.is_file():
        raise OrderError("%s is missing" % profile)
    target = Path(args.out).expanduser()
    target.parent.mkdir(parents=True, exist_ok=True)
    nm = llvm_tool(engine, "llvm-nm")
    scores = profile_scores(profile, llvm_tool(engine, "llvm-profdata"), args.top)
    candidates = set(scores)
    candidates.update("_" + name for name in scores)
    symbols = read_symbols(Path(args.symbols).expanduser(), nm, candidates)
    ranked = []
    for symbol in symbols:
        score = scores.get(symbol[1:]) if symbol.startswith("_") else None
        ranked.append((scores[symbol] if score is None else score, symbol))
    ranked.sort(key=lambda item: (-item[0], item[1]))
    temporary = target.with_name(target.name + ".partial")
    with temporary.open("w", encoding="utf-8") as output:
        output.write("# yoko order file: hot functions from %s\n" % profile.name)
        for _, name in ranked:
            output.write(name + "\n")
    temporary.replace(target)
    print("yoko: wrote %s with %d symbols" % (target, len(ranked)), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (OrderError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit("yoko: %s" % error) from error
