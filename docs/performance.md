# performance

## what the counters mean

the overlay counts display callbacks and the longest interval between
them. a callback can arrive without a new page frame. a high callback
rate can coexist with a slow script or a long layout.

`yk_performance.h` keeps process-wide counters for baseline, Maglev,
TurboFan and regular expression code. collection, style and layout time
are recorded in microseconds. compare deltas over the same interval.
work can overlap across threads. adding the counters does not give wall
time.

## where a frame waits

the input path has a touch acknowledgement timeout. Blink raises the
priority of pending rendering work after one frame interval during a
compositor gesture and two otherwise, capped at 100 ms. on armv7 each thread group runs at most one
best-effort task at a time. a long task already running can still delay
the next frame.

an offset read can force layout. the engine reuses the layout object
updated for that read. SVG path queries at zero can skip the walk to
the end. the software image cache can choose a smaller JPEG decode for
a smaller destination. check the rendered result as well as the time.

## comparing runs

1. keep the same page version, OS, slice, orientation and package type.
   record the running JIT mode and hardware graphics setting after restart
2. use a fresh launch for cold runs. record warm runs separately. keep the
   same tabs open and use the same overlay setting on both sides
3. record each complete WebSprint or Speedometer run and its subtests. compare medians
   and spread. keep failed runs and memory warnings in the notes
4. repeat scrolling, typing and the [rendering checks](testing.md#rendering).
   watch frame gaps, memory growth and incorrect pixels

for compiler profiles and function order see [build](build.md#performance-inputs).
keep the order file with the slice it came from. a profile change can
invalidate much more of the build than an implementation change.
