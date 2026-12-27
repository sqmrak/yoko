# pgo

`meow build engine-profiles` reads the profile names from the pinned Chromium
tree. armv7 merges the bundled Linux profile with Android arm32. arm64 uses
the mac arm profile. update the download hashes in `tools/engine/pgo.py`
when changing Chromium revisions. use `--linux-only` for the bundled input
alone. set `YOKO_LLVM_PROFDATA` to select the merge tool.

```bash
python3 tools/engine/pgo.py --slice armv7 --out pgo/armv7.profdata
python3 tools/engine/pgo.py --slice arm64 --out pgo/arm64.profdata
YOKO_PGO=use YOKO_PGO_PROFILE=pgo/armv7.profdata meow build yoko-armv7
```
