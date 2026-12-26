# WebGL

a page can render into its own framebuffer and then draw to the canvas.
the page sees WebGL state. ANGLE translates the bindings to the current
OpenGL ES context. the window surface and an offscreen target have
different backing storage.

## a single binding on ES2

where separate read and draw bindings are absent, binding either target
changes both. `StateManagerGL::bindFramebuffer` normalizes the target
before looking at cached state. otherwise a later bind can look redundant
while the driver still points at the other framebuffer.

EAGL attaches the color and depth-stencil buffers. for a nonempty drawable
it checks completeness before keeping the framebuffer id. an incomplete
target is deleted and the allocation reports failure. a zero-sized view
can occur during layout.

## check a change

serve [the rendering page](../tests/rendering.html) as described in
[tests](testing.md#rendering). the framebuffer switches exercise the
transition back to the canvas. check the final green result, rotate and
resume the app. a canvas failure and a stale piece of the surrounding
page lead to different checks. the latter also depends on
[drawable preservation](graphics.md).

the available formats and extensions depend on the context. a successful
ES2 draw alone says nothing about support for a newer context.
