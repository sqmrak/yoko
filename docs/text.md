# fonts and text

the interface uses UIKit. pages go through Blink, Skia and CoreText.
changing the interface language changes the string table. it leaves
the page's font selection and language preferences alone.

## the launch name

`art/branding/launch-name.png` is the white Yoko wordmark in Metropolis
Bold. the image occupies 88 by 30 points. the second and third scales
occupy the same bounds. `stage.py` checks their pixel sizes before copying
them. the splash uses a separate accessibility label so the name remains
readable to assistive technology.

## page fonts

the single-character CoreText cache holds 128 results per thread. it
avoids repeating a lookup for common characters. a shaped run still
needs the text around a character for ligatures and combining marks.

Blink keeps four decoded web fonts. an entry can have at most 128 KiB of
encoded data and 512 KiB after decoding. a hit requires the source bytes
to match. a larger font can still go through the decoder. a failed decode
does not become a reusable face.

the optional local emoji font is copied with its notice when present.
leave it out of distributed source and packages. see
[the notice](../app/NOTICE-Emoji.txt).

## checking fallback

open [font-frames.html](../tests/font-frames.html) through the
[test server](testing.md#armv7-response-buffers). compare mixed-case family
names, missing glyphs and scrolling. on armv7 check the change in mapped
memory in a fresh process. loading an entire font collection for one
ordinary latin run can consume space needed by later page allocations.
