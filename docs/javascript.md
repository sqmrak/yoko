# JavaScript

V8 starts in the app process. three things decide whether it can emit
machine code. the package must allow it, the last launch must have left
JIT enabled and the system must accept executable memory.

## before the first isolate

`yk_startup.cc` reads `YKInterpreterBuild` and the startup files. arm64 probes
a JIT mapping. armv7 tries an executable mapping and a change of protection
before trying a fixed JIT region. the probes run in a child because the
system can terminate a process on access. when the sandbox denies fork on
arm64, yoko checks whether the kernel grants a writable executable MAP_JIT
page and releases it without running code. a rejected mapping or a failed
child probe selects `--jitless`.

the process can still die between a successful probe and the first isolate.
`BeginJitStart` creates `jit-starting` exclusively before V8 commits to
JIT. failure to create it selects the interpreter. the main isolate clears
the marker once ready. a later regular launch renames a leftover marker to
`jitless`. developer settings can request another attempt on restart.

when a host loads yoko as a guest image, startup skips the probe and
uses the interpreter. the guest uses its own Chromium resources when the
host bundle lacks them. [YKWebView](webview.md) also runs in interpreter
mode.

## compilation

Sparkplug produces baseline code. Maglev and TurboFan can spend more time
on frequently executed functions. the flags in `yk_memory_budget.h` depend
on the slice, physical memory and the kind of code region. the smallest
armv7 budget favors size. a fixed region on a small system limits background
compilation because queued work also needs space for its output.

look at the running mode and compilation counters together. enabling JIT
in settings requests a mode for the next launch. compiling a function
depends on the code the page runs and the tiers built for that slice.

## changing startup

`tests/test_jit_start.cc` covers the marker lifecycle. keep an interrupted
launch, a clean launch and a disabled launch separate. check the
[Filza package](packages.md) too. its plist decision takes
precedence over a saved preference.
