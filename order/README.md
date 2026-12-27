# order

`meow build engines-fast` scans each slice's object directory with
`llvm-nm`. it ranks matching symbols by profile count and fails if none
match. the default limit is 20000 functions. `--top 0` reads all functions.

to use a separate symbol list, save the output of `llvm-nm --defined-only`
and pass its path to `--symbols` in place of the object directory.

```bash
python3 tools/engine/order.py \
  --profile pgo/armv7.profdata \
  --symbols build/engine/chromium/out/yoko-armv7/obj \
  --out order/armv7.order
YOKO_ORDER=use YOKO_ORDER_FILE=order/armv7.order meow build yoko-armv7
```
