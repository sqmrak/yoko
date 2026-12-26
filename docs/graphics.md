# graphics

Blink supplies layout and paint work. the compositor chooses tiles, Skia
rasterizes and ANGLE reaches OpenGL ES through EAGL. the display surface
is a `CAEAGLLayer`. UIKit owns the view and its bounds. the renderbuffer
has pixel dimensions.

## one frame

a display callback supplies a timestamp. the link starts paused and a
duplicate timestamp does not advance the frame. the compositor can reuse
unchanged content. at presentation the color renderbuffer has to belong
to the current drawable at its current size.

a retained drawable keeps color between swaps. Skia can restrict drawing
to the damaged rectangle and ANGLE presents the result. depth and stencil
can be discarded at the end of the frame. preserving color costs memory.
on ios 6 the layer requests no retained backing. ANGLE reads that property
when reporting partial swap support, so the compositor uses full swaps.

## resize and resume

rotate while a small element moves against a stationary background.
check both the old location and the new edges of the viewport. a stale
rectangle can mean the previous color buffer was lost before a partial
draw. an incomplete framebuffer points to the attachments instead.
see [WebGL](webgl.md) for binding state and [video](media.md) for surfaces
that outlive a frame.

the hardware graphics setting changes startup switches. restart before
comparing the software path. record the OS and slice with the result.
