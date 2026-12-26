# the Chromium tree

`tools/engine/common.py` pins the source version, archive name and SHA-256.
`engine-fetch` checks the archive before extraction. `engine-setup` prepares
the host tools and SDKs. `engine-prepare` applies the manifest and puts
`engine/yoko_ios` at the top of the checkout as `yoko_ios`.

## where a change lives

edit the overlay in this repository. the copy under the engine work
directory gets replaced on prepare. for an upstream file, save the file as
it stands after the last patch. make the change against that version and
save a unified diff with paths relative to the Chromium root. keep the
`a/` and `b/` prefixes. the next patch sees what the previous one wrote.

put the patch in `patches/ios` with the next number. append its digest and
basename to `manifest.txt` from that directory. describe the reason in
[the series notes](../patches/README.md). a changed patch needs a new
digest in its original position.

```bash
(cd patches/ios && sha256sum -c manifest.txt)
meow test
meow build engine-prepare
src=${YOKO_ENGINE_SRC:-${YOKO_ENGINE_WORK:-build/engine}/chromium}
ninja -C "$src/out/yoko-armv7" -n yoko_ios:yoko
```

the last command needs an existing GN output directory. use
`meow build engine-armv7` for the first build. the equivalent arm64 output
is `out/yoko-arm64`.

## incremental work

the patch state keeps the original files needed for replay. keep that
directory with the tree it describes. another checkout can use the same
`YOKO_ENGINE_WORK` if only one prepare or build writes to it at a time.
each slice has its own objects, both consume the same source files.

`meow why engine-armv7` explains the outer step. Ninja sees the generated
commands and file dependencies inside it. when only the artwork changed,
inspect staging first. when a single implementation file changes, look for
its object, containing archive and link. a changed generator can also
invalidate generated sources and host tools.
