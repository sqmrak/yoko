# pgo

The linker can use a PGO profile from a build of the same Chromium release. The
profile is not committed: it is large and belongs to the compiler and the device
that produced it.

`tools/engine/pgo.py` prepares one from the release's Linux profile. For the
32-bit slice it merges the Android 32-bit profile named by the same source.
Both names come from the pinned Chromium tree, not from a fixed URL.

```bash
python3 tools/engine/pgo.py --slice armv7 --out pgo/armv7.profdata
python3 tools/engine/pgo.py --slice arm64 --out pgo/arm64.profdata
YOKO_PGO=use YOKO_PGO_PROFILE=pgo/armv7.profdata meow build yoko-armv7
```

The merge tool is `llvm-profdata`; set `YOKO_LLVM_PROFDATA` to choose one. A
profile file beside the tree changes nothing unless `YOKO_PGO=use` names it.
The source, compiler and profile revision must agree.
