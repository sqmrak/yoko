# logs and crashes

## find the right run

open developer settings for the overlay and logs. enabling the overlay
also requests informational logging on the next launch. record the OS,
architecture, package variant, JIT state and hardware graphics setting.
on arm64 the startup log gives the size of each PartitionAlloc pool.
the first committed main frame after V8 initializes logs the running JIT
state and the startup mode.

the [data directory](data.md) holds `yoko.log`, `yoko.previous.log`,
`yoko.previous-2.log` and `yoko.previous-3.log`. after one restart the
failure usually belongs to the first previous log. compare timestamps
and process ids. another launch rotates the files again.

## match a crash

keep the executable and link map or symbols from the failing build.
two packages with the same version can have different code addresses.
compare the image UUID in the report with the UUID of the matching
Mach-O slice. a universal executable has one UUID per slice.

```bash
lipo -info Yoko
otool -arch armv7 -l Yoko | grep -A2 LC_UUID
otool -arch armv7 -l Yoko | grep -A4 'segname __TEXT' | head
```

find the image containing the program counter of the crashed thread.
subtract its runtime load address and add the linked text segment address
to look up a symbol in that image's map. a system driver address needs
that driver's image. the last message from the app can be on another
thread entirely.

## narrow the failure

- for a failed reservation compare the request size with the earlier
  [pressure messages](memory.md). save the virtual size as well as RSS
- for a graphics failure note rotation, backgrounding, video and whether
  the [framebuffer test](webgl.md) completed
- for a launch failure check `jit-starting` and `jitless` before changing
  settings. the next process can already have recovered to the interpreter
- for a lost tab check the saved regular list and the storage status before
  treating an evicted live page as a lost database row

remove URLs, tokens, cookies and private filenames from reports. keep raw
logs, databases, dumps and symbol files out of the source tree.
