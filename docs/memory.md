# memory on armv7

a page can fail to reserve 2 MiB while the system still has free physical
pages. the allocator needs one continuous range at the right alignment.
the executable, thread stacks, code regions, fonts, tiles and page data
all compete for that range.

## reading the log

`yk_memory_report.mm` records resident and virtual bytes from task info.
free pages come from host statistics and physical memory from
`hw.memsize`. the log divides by 1024 twice. the free page count describes
the system. virtual size describes mappings in this process. neither
number gives the largest aligned hole.

## when the browser asks for memory back

`checkAddressSpace` samples virtual size while a live page is selected.
the first threshold starts pressure handling. later requests depend on
growth since the last one.

| virtual size | action |
| --- | --- |
| 800 MiB | start moderate pressure, repeat after 24 MiB of growth |
| 864 MiB | release previews, discard background pages on crossing and request critical pressure |
| 896 MiB | request again on crossing and reduce the growth step to 8 MiB |
| below 768 MiB | reset a previous pressure baseline |

small drops near a boundary keep the previous threshold armed. this
avoids collecting on every sample when the reading moves back and forth.
the OS can also send a memory warning independently.

## reservations

the platform delegate requests a reserve of five superpages. a direct
mapping needs space for guards and alignment. for inaccessible anonymous
PartitionAlloc mappings the Mach alignment mask can find a hole without
requesting extra padding. the next extent hint can skip a usable lower
address. on a space failure the allocator searches from zero before
releasing the reserve and trying again.

the reserve buys a retry. it cannot make an occupied range free. for a
failure keep the allocation size, failing thread and preceding pressure
messages together. see [debugging](debug.md).
