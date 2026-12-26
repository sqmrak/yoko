# order

The order file tells the linker to lay the functions that run together on the
same code pages. On a 32-bit device this saves memory and the read-ahead of the
first pages.

`tools/engine/order.py` ranks functions by the counts in a PGO profile and
keeps the names that are present in a symbol list. It reads the hottest 20000
functions by default; `--top 0` reads every function. Give it an unstripped
link, an object directory, or the output of `llvm-nm`:

```bash
python3 tools/engine/order.py \
  --profile pgo/armv7.profdata \
  --symbols build/engine/armv7/Yoko \
  --out order/armv7.order
YOKO_ORDER=use YOKO_ORDER_FILE=order/armv7.order meow build yoko-armv7
```

The build strips its final executable. Use a build made for profiling or the
object directory under `build/engine/chromium/out/yoko-armv7` as the symbol
source. The output is ignored by git, like the profile.
